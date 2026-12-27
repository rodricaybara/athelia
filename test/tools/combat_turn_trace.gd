extends RefCounted

## CombatTurnTrace — Medición PASIVA de oportunidades ofensivas de los enemigos (M-2D.1). SOLO PRUEBAS.
## Spec: docs/movimiento_m2d1_spec.md.
##
## Garantías: solo LEE Combat/Skills/Resources/GameLoop por su API pública. No emite señales, no pide
## movimientos ni acciones, no usa RNG, no llama a get_candidates, estimate_damage ni CombatAI, y no
## escribe en los .jsonl de eventos. Las búsquedas van sobre un tablero propio reconstruido del estado.
##
## El análisis (analyze, classify) es estático y puro: trabaja sobre el registro del turno, que
## guarda todo lo necesario para recalcular G, F y la categoría sin volver a ejecutar.

## Modo `tie` (M-2D.2): solo se guardan los turnos con intervención del desempate, sin categorías
## (sin alcance exigido a los enemigos, A-P-D no significan lo mismo).
const PLAYER_ID: String = "player"
const STATE_BUFFS: Array[String] = ["staggered", "disarmed", "vulnerable"]
## Cambios entre el estado esperado y el posterior que invalidan el turno, en orden de motivo.
const INVALIDATING: Array[String] = ["cambio_conjunto", "cambio_posicion", "cambio_posicion_actor",
	"cambio_ocupacion", "cambio_ofensivas"]

## Puntos de inyección de las pruebas. Sin definir, se lee del juego.
var state_provider: Callable = Callable()     # func(actor_id) -> Dictionary (ver _read_state)
var enemy_check: Callable = Callable()        # func(actor_id) -> bool

var _attached: bool = false
var _turns: Array = []
var _unassigned: Array = []
var _open: Dictionary = {}
var _next_id: int = 0
var _last_seq: int = -1
var _tie_only: bool = false
var _interventions: Array = []
var _tie_counts: Dictionary = {}


func attach() -> void:
	if _attached:
		return
	EventBus.enemy_turn_started.connect(_on_turn_started)
	EventBus.combatant_moved.connect(_on_moved)
	EventBus.ai_decision_made.connect(_on_decision)
	EventBus.combat_action_started.connect(_on_action_started)
	EventBus.combat_action_failed.connect(_on_action_failed)
	EventBus.combat_action_completed.connect(_on_action_completed)
	_attached = true


func detach() -> void:
	if not _attached:
		return
	EventBus.enemy_turn_started.disconnect(_on_turn_started)
	EventBus.combatant_moved.disconnect(_on_moved)
	EventBus.ai_decision_made.disconnect(_on_decision)
	EventBus.combat_action_started.disconnect(_on_action_started)
	EventBus.combat_action_failed.disconnect(_on_action_failed)
	EventBus.combat_action_completed.disconnect(_on_action_completed)
	_attached = false


## Prepara un combate nuevo.
func begin(tie_only: bool = false) -> void:
	_tie_only = tie_only
	_interventions = []
	_tie_counts = count([], [])
	_turns = []
	_unassigned = []
	_open = {}
	_next_id = 0
	_last_seq = -1


## Cierra lo que quede abierto y devuelve los turnos, los eventos sin asociar y los recuentos.
func finish() -> Dictionary:
	_close_open()
	if not _tie_only:
		return {"turns": _turns, "unassigned": _unassigned, "counts": count(_turns, _unassigned)}
	var counts: Dictionary = {"turns": _tie_counts["turns"], "tie": _tie_counts["tie"],
		"tie_fallos": _tie_counts["tie_fallos"], "checks": {
			"replica_distinta": _tie_counts["checks"]["replica_distinta"],
			"desempate_sin_explicacion": _tie_counts["checks"]["desempate_sin_explicacion"]},
		"unassigned": count([], _unassigned)["unassigned"]}
	return {"interventions": _interventions, "unassigned": _unassigned, "counts": counts}


# ================================================================ señales

func _on_turn_started(actor_id: String) -> void:
	_close_open()
	_next_id += 1
	_open = {
		"turn": _next_id,
		"actor": actor_id,
		"step_id": GameLoop.get_turn_step_id(),
		"round": GameLoop.round_number,
		"initial": _state(actor_id),
		"post": {},
		"moves": [],
		"decision": {},
		"seq": null,
		"requests": {},   # request_id (texto) -> {skill_id, target, attack, reserve, failed}
		"close": {},
	}


func _on_moved(entity_id: String, from: Vector2i, to: Vector2i, _path: Array[Vector2i], cost: int, _remaining: int) -> void:
	if not _is_enemy(entity_id):
		return
	if not _is_open_for(entity_id) or not (_open["decision"] as Dictionary).is_empty():
		_reject("combatant_moved", entity_id, "tardio" if not _is_open_for(entity_id) else "ambiguo")
		return
	(_open["moves"] as Array).append({"from": [from.x, from.y], "to": [to.x, to.y], "cost": cost})


func _on_decision(event: Dictionary) -> void:
	var actor: String = String(event.get("actor_id", ""))
	if not _is_enemy(actor):
		return
	var seq: int = int(event.get("decision_seq", -1))
	if not _is_open_for(actor):
		_reject("ai_decision_made", actor, "tardio")
		return
	if _open["seq"] != null:
		if seq != int(_open["seq"]):
			_reject("ai_decision_made", actor, "tardio" if seq < int(_open["seq"]) else "ambiguo")
		return   # un reintento: solo vale la primera decisión
	if seq <= _last_seq:
		_reject("ai_decision_made", actor, "tardio")
		return
	_open["seq"] = seq
	_last_seq = seq
	_open["decision"] = _read_decision(event)
	_open["post"] = _state(actor)


func _on_action_started(action_data: Dictionary) -> void:
	var actor: String = String(action_data.get("actor", ""))
	if not _is_enemy(actor):
		return
	if not _is_open_for(actor) or _open["seq"] == null or int(action_data.get("decision_seq", -1)) != int(_open["seq"]):
		_reject("combat_action_started", actor, "tardio" if not _is_open_for(actor) else "ambiguo")
		return
	var skill_id: String = String(action_data.get("skill_id", ""))
	(_open["requests"] as Dictionary)[str(int(action_data.get("request_id", -1)))] = {
		"skill_id": skill_id,
		"target": String(action_data.get("target", "")),
		"attack": _is_attack(skill_id),
		"reserve": bool(action_data.get("reserve", false)),
		"failed": "",
	}


func _on_action_failed(actor: String, reason: String, request_id: int) -> void:
	if not _is_enemy(actor):
		return
	if not _is_open_for(actor) or not (_open["requests"] as Dictionary).has(str(request_id)):
		_reject("combat_action_failed", actor, "tardio" if not _is_open_for(actor) else "ambiguo")
		return
	_open["requests"][str(request_id)]["failed"] = reason


func _on_action_completed(result: Dictionary) -> void:
	var actor: String = String(result.get("actor", ""))
	if not _is_enemy(actor):
		return
	if not _is_open_for(actor):
		_reject("combat_action_completed", actor, "tardio")
		return
	var request_id: String = str(int(result.get("request_id", -1)))
	var skipped: bool = result.get("skipped", false) == true
	var known: bool = (_open["requests"] as Dictionary).has(request_id)
	var seq: Variant = result.get("decision_seq", null)
	if not known and not (skipped and seq != null and _open["seq"] != null and int(seq) == int(_open["seq"])):
		_reject("combat_action_completed", actor, "ambiguo")
		return
	_open["close"] = {
		"request_id": request_id if known else "",
		"skipped": skipped,
		"staggered": result.get("staggered", false) == true,
		"disarmed": result.get("disarmed", false) == true,
		"fled": result.get("fled", false) == true,
		"reason": _text(result.get("reason", "")),
	}
	_close_open()


func _close_open() -> void:
	if _open.is_empty():
		return
	classify(_open)
	if _tie_only:
		_accumulate(_tie_counts, _open)
		if _open.has("intervention"):
			_interventions.append({"turn": _open["turn"], "actor": _open["actor"], "round": _open["round"],
				"step_id": _open["step_id"], "intervention": _open["intervention"]})
	else:
		_turns.append(_open)
	_open = {}


func _is_open_for(actor: String) -> bool:
	return not _open.is_empty() and String(_open["actor"]) == actor


func _reject(signal_name: String, actor: String, reason: String) -> void:
	_unassigned.append({"signal": signal_name, "actor": actor, "motivo": reason,
		"turno_abierto": int(_open.get("turn", 0))})


# ================================================================ lectura del juego

func _is_enemy(actor: String) -> bool:
	if enemy_check.is_valid():
		return bool(enemy_check.call(actor))
	return not actor.is_empty() and actor != PLAYER_ID and Combat.get_side(actor) == CombatTags.SIDE_ENEMY


func _is_attack(skill_id: String) -> bool:
	var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if skill_def == null:
		return false
	for effect in skill_def.effects:
		if String(effect.get("type", "")).to_upper() == "DAMAGE":
			return true
	return false


func _state(actor: String) -> Dictionary:
	if state_provider.is_valid():
		return state_provider.call(actor)
	return _read_state(actor)


## Estado del turno: {alive, in_combat, size, cells{id:[x,y]}, actor_cell, budget, staggered,
## disarmed, opponents{id:{cell,hp,buffs}}, offensives[{skill_id,range}], unavailable{skill:motivo}}
func _read_state(actor: String) -> Dictionary:
	var board: CombatBoardState = Combat.get_board_snapshot()
	var cells: Dictionary = {}
	for entity_id in board.placed_ids():
		cells[entity_id] = _xy(board.cell_of(entity_id))
	var opponents: Dictionary = {}
	for opponent_id in Combat.get_opponent_ids(actor):
		if not board.has(opponent_id):
			continue
		var buffs: Array = STATE_BUFFS.filter(func(b: String) -> bool: return Combat.has_buff(opponent_id, b))
		opponents[opponent_id] = {"cell": cells[opponent_id],
			"hp": Resources.get_resource_amount(opponent_id, "health"), "buffs": buffs}
	var offensives: Array = []
	for entry: Dictionary in Combat.get_offensive_ranges(actor):
		offensives.append({"skill_id": String(entry["skill_id"]), "range": int(entry["range"])})
	var alive: bool = Resources.has_entity(actor) and not Combat.is_fled(actor) \
			and Resources.get_resource_amount(actor, "health") > 0.0
	var state: Dictionary = {
		"in_combat": GameLoop.is_in_combat(),
		"alive": alive,
		"size": _xy(board.size()),
		"cells": cells,
		"actor_cell": cells.get(actor, []),
		"budget": Combat.get_movement_left(actor),
		"staggered": Combat.has_buff(actor, "staggered"),
		"disarmed": Combat.has_buff(actor, "disarmed"),
		"opponents": opponents,
		"offensives": offensives,
		"unavailable": _unavailable(actor, offensives),
	}
	if Combat.is_tie_reachable_enabled(actor):
		state["tie_reachable"] = true
	return state


## Por qué no está utilizable cada habilidad de ataque desbloqueada del actor.
func _unavailable(actor: String, offensives: Array) -> Dictionary:
	var result: Dictionary = {}
	if not Skills.has_entity(actor):
		return result
	var usable: Array = offensives.map(func(e: Dictionary) -> String: return e["skill_id"])
	for entry in Skills.get_entity_skill_snapshot(actor):
		var skill_id: String = entry.skill_id
		if entry.mode != "COMBAT" or not entry.is_unlocked or usable.has(skill_id):
			continue
		var skill_def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if skill_def == null or skill_def.target_type == "SELF" or not _is_attack(skill_id):
			continue
		var reason: String = "otro"
		var instance: SkillInstance = Skills.get_skill_instance(actor, skill_id)
		var cost: ResourceBundle = skill_def.get_cost_bundle()
		if Combat.has_buff(actor, "disarmed"):
			reason = "desarme"
		elif Combat.get_weapon_block_reason(actor, skill_id) != "":
			reason = "arma"
		elif instance != null and instance.is_on_cooldown():
			reason = "cooldown"
		elif cost != null and not cost.is_empty() and not Resources.can_pay(actor, cost):
			reason = "coste"
		result[skill_id] = reason
	return result


static func _read_decision(event: Dictionary) -> Dictionary:
	var chosen: Dictionary = event.get("chosen", {})
	var chosen_id: String = String(chosen.get("action_id", ""))
	var had_attack: bool = false
	var chosen_attack: bool = false
	for candidate: Dictionary in event.get("candidates", []):
		if (candidate.get("tags", []) as Array).has(CombatTags.TAG_ATTACK):
			had_attack = true
			if String(candidate.get("action_id", "")) == chosen_id:
				chosen_attack = true
	return {
		"kind": _text(event.get("kind", "")),
		"morale": _text(event.get("morale_state", "")),   # null en los actores sin moral
		"attack_candidate": had_attack,
		"chosen": chosen_id,
		"chosen_attack": chosen_attack,
	}


static func _text(value: Variant) -> String:
	return "" if value == null else str(value)


static func _xy(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


# ================================================================ análisis (puro)

static func _v(xy: Array) -> Vector2i:
	return Vector2i(int(xy[0]), int(xy[1]))


static func _board_of(state: Dictionary) -> CombatBoardState:
	var board := CombatBoardState.new()
	board.configure({"columns": int(state["size"][0]), "rows": int(state["size"][1])})
	for entity_id: String in state["cells"]:
		board.place(entity_id, _v(state["cells"][entity_id]))
	return board


## Casillas desde las que se puede atacar, por (skill, oponente), entre las de `cells`
## ({casilla: coste}). Se queda con la de menor coste (empate: y, x).
static func _witnesses(state: Dictionary, cells: Dictionary) -> Array:
	var result: Array = []
	for offensive: Dictionary in state["offensives"]:
		for opponent_id: String in state["opponents"]:
			var goal: Vector2i = _v(state["opponents"][opponent_id]["cell"])
			var found: int = 0
			var best: Array = []
			for cell: Vector2i in cells:
				if CombatBoardState.distance(cell, goal) > int(offensive["range"]):
					continue
				found += 1
				var key: Array = [int(cells[cell]), cell.y, cell.x]
				if best.is_empty() or key < best:
					best = key
			if found > 0:
				result.append({"skill_id": offensive["skill_id"], "opponent": opponent_id, "cells": found,
					"cell": [best[2], best[1]], "cost": best[0]})
	return result


## Casilla propia (coste 0) más las alcanzables con `budget`.
static func _reach(board: CombatBoardState, actor: String, budget: int) -> Dictionary:
	var result: Dictionary = {board.cell_of(actor): 0}
	var found: Dictionary = board.reachable(actor, budget)
	for cell: Vector2i in found:
		result[cell] = int(found[cell]["cost"])
	return result


## G, F, réplica del planificador y detalle de L. {} si el actor no tiene casilla en el estado inicial.
static func analyze(record: Dictionary) -> Dictionary:
	var initial: Dictionary = record["initial"]
	var actor: String = record["actor"]
	if (initial.get("actor_cell", []) as Array).is_empty():
		return {}
	var board: CombatBoardState = _board_of(initial)
	var origin: Vector2i = _v(initial["actor_cell"])
	var g: Array = _witnesses(initial, _reach(board, actor, int(initial["budget"])))

	var ranges: Array[int] = []
	for offensive: Dictionary in initial["offensives"]:
		ranges.append(int(offensive["range"]))
	var opponent_ids: Array = (initial["opponents"] as Dictionary).keys()
	var plan: Dictionary = CombatMovementPlanner.plan(board, actor, int(initial["budget"]), opponent_ids, ranges,
			"", bool(initial.get("tie_reachable", false)))

	var f: Array = []
	var post: Dictionary = record["post"]
	if not post.is_empty() and not (post.get("actor_cell", []) as Array).is_empty():
		f = _witnesses(post, {_v(post["actor_cell"]): 0})

	var l_type: String = ""
	if g.is_empty():
		var size: Vector2i = _v(initial["size"])
		var full: Dictionary = _reach(board, actor, size.x * size.y)
		var attack_cells: Dictionary = {}
		for x in size.x:
			for y in size.y:
				var cell := Vector2i(x, y)
				if cell != origin and not board.is_free(cell):
					continue
				if not _witnesses(initial, {cell: 0}).is_empty():
					attack_cells[cell] = true
		if attack_cells.is_empty():
			l_type = "L1"
		elif attack_cells.keys().any(func(c: Vector2i) -> bool: return full.has(c)):
			l_type = "L3"
		else:
			l_type = "L2"
	return {
		"g": g,
		"f": f,
		"plan": {"moves": bool(plan["moves"]), "destination": _xy(plan["destination"]),
			"target": String(plan["target_id"]), "reason": String(plan["reason"]), "tie": plan.get("tie", {})},
		"l_type": l_type,
	}


## ¿Llamó el juego al planificador en este turno? No si está aturdido o con la moral rota. Sin
## decisión ni movimiento no se sabe.
static func _planner_ran(record: Dictionary) -> bool:
	var initial: Dictionary = record["initial"]
	if not bool(initial.get("alive", true)) or bool(initial.get("staggered", false)):
		return false
	var decision: Dictionary = record["decision"]
	if decision.is_empty():
		return not (record["moves"] as Array).is_empty()
	return String(decision["morale"]).to_upper() != "BROKEN"


## Registro de la intervención del desempate (spec §4.1). {} si no intervino.
static func intervention(record: Dictionary) -> Dictionary:
	var analysis: Dictionary = record["analysis"]
	if analysis.is_empty() or not _planner_ran(record):
		return {}
	var plan: Dictionary = analysis["plan"]
	var tie: Dictionary = plan["tie"]
	if tie.is_empty():
		return {}
	var chosen: String = tie["chosen"]
	var reachable: Array = tie["reachable"]
	var kind: String = "ninguno_alcanzable"
	if not reachable.is_empty():
		kind = "cambia" if chosen != String(tie["tied"][0]) else "mantiene_alcanzable"

	var post: Dictionary = record["post"]
	var moves: Array = record["moves"]
	var final_cell: Array = post["actor_cell"] if not post.is_empty() else \
			(moves[-1]["to"] if not moves.is_empty() else record["initial"]["actor_cell"])
	var distance: int = -1
	var can_attack: bool = false
	if not post.is_empty() and (post["opponents"] as Dictionary).has(chosen) and not final_cell.is_empty():
		distance = CombatBoardState.distance(_v(final_cell), _v(post["opponents"][chosen]["cell"]))
		for offensive: Dictionary in post["offensives"]:
			can_attack = can_attack or distance <= int(offensive["range"])

	var failure: String = ""
	if not reachable.is_empty() and not can_attack:
		if bool(plan["moves"]) and moves.is_empty():
			failure = "movimiento_rechazado"
		elif post.is_empty():
			failure = "sin_decision"   # actor caído o huido por el camino, o turno sin cierre
		elif INVALIDATING.any(func(k: String) -> bool: return changes(record).has(k)):
			failure = "cambio_estado"
		else:
			failure = "sin_explicacion"
	return {"tied": tie["tied"], "reachable": reachable, "chosen": chosen, "type": kind,
		"destination": plan["destination"], "observed": moves[0]["to"] if not moves.is_empty() else [],
		"final_cell": final_cell, "final_distance": distance, "can_attack": can_attack, "failure": failure}


## Diferencias entre el estado esperado (inicial + movimiento propio) y el posterior.
static func changes(record: Dictionary) -> Dictionary:
	var initial: Dictionary = record["initial"]
	var post: Dictionary = record["post"]
	var actor: String = record["actor"]
	var result: Dictionary = {}
	var moves: Array = record["moves"]
	var expected_actor: Array = initial["actor_cell"] if moves.is_empty() else moves[-1]["to"]
	if moves.size() > 1 or post["actor_cell"] != expected_actor:
		result["cambio_posicion_actor"] = {"esperado": expected_actor, "observado": post["actor_cell"], "movimientos": moves.size()}

	var before: Dictionary = initial["opponents"]
	var after: Dictionary = post["opponents"]
	var ids_before: Array = before.keys()
	var ids_after: Array = after.keys()
	ids_before.sort()
	ids_after.sort()
	if ids_before != ids_after:
		result["cambio_conjunto"] = {"esperado": ids_before, "observado": ids_after}
	for opponent_id: String in before:
		if not after.has(opponent_id):
			continue
		if before[opponent_id]["cell"] != after[opponent_id]["cell"]:
			_add(result, "cambio_posicion", opponent_id, before[opponent_id]["cell"], after[opponent_id]["cell"])
		if before[opponent_id]["hp"] != after[opponent_id]["hp"] or before[opponent_id]["buffs"] != after[opponent_id]["buffs"]:
			_add(result, "cambio_vida_estado", opponent_id, before[opponent_id], after[opponent_id])

	var others: Dictionary = {}
	for entity_id: String in (initial["cells"] as Dictionary).keys() + (post["cells"] as Dictionary).keys():
		if entity_id != actor and not before.has(entity_id) and not after.has(entity_id):
			others[entity_id] = true
	for entity_id: String in others:
		var was: Variant = initial["cells"].get(entity_id, null)
		var now: Variant = post["cells"].get(entity_id, null)
		if was != now:
			_add(result, "cambio_ocupacion", entity_id, was, now)

	if initial["offensives"] != post["offensives"]:
		result["cambio_ofensivas"] = {"esperado": initial["offensives"], "observado": post["offensives"]}
	return result


static func _add(result: Dictionary, kind: String, id: String, expected: Variant, observed: Variant) -> void:
	if not result.has(kind):
		result[kind] = {}
	result[kind][id] = {"esperado": expected, "observado": observed}


## Añade al registro `analysis`, `changes`, `category` y `detail`. Orden: X, A, B, L, P, D.
static func classify(record: Dictionary) -> void:
	var initial: Dictionary = record["initial"]
	var post: Dictionary = record["post"]
	var close: Dictionary = record["close"]
	var decision: Dictionary = record["decision"]
	record["analysis"] = analyze(record)
	record["changes"] = changes(record) if not post.is_empty() and not (record["analysis"] as Dictionary).is_empty() else {}
	var analysis: Dictionary = record["analysis"]
	var detail: Dictionary = {}
	record["detail"] = detail
	record.erase("intervention")
	if not analysis.is_empty() and _planner_ran(record):
		var replica: Dictionary = analysis["plan"]
		var observed: Array = record["moves"]
		detail["replica_ok"] = replica["destination"] == observed[0]["to"] \
				if bool(replica["moves"]) and not observed.is_empty() else bool(replica["moves"]) == (not observed.is_empty())
		var found: Dictionary = intervention(record)
		if not found.is_empty():
			record["intervention"] = found

	var x_reason: String = ""
	if not bool(initial.get("in_combat", true)) or not bool(initial.get("alive", true)):
		x_reason = "sin_vida"
	elif analysis.is_empty():
		x_reason = "sin_casilla"
	elif close.is_empty():
		x_reason = "sin_cierre"
	elif decision.is_empty():
		x_reason = "sin_decision"
	else:
		for kind in INVALIDATING:
			if (record["changes"] as Dictionary).has(kind):
				x_reason = kind
				break
	if x_reason != "":
		record["category"] = "X"
		detail["motivo"] = x_reason
		return

	var g: bool = not (analysis["g"] as Array).is_empty()
	var f: bool = not (analysis["f"] as Array).is_empty()
	var rejected: Array = []
	var resolved_attack: bool = false
	for request_id: String in record["requests"]:
		var request: Dictionary = record["requests"][request_id]
		if not request["attack"]:
			continue
		if request["failed"] != "":
			rejected.append(request["failed"])
		elif request_id == close["request_id"] and not close["skipped"] and not close["staggered"] \
				and not close["disarmed"] and not close["fled"]:
			resolved_attack = true

	var plan: Dictionary = analysis["plan"]
	var moves: Array = record["moves"]
	var broken: bool = String(decision["morale"]).to_upper() == "BROKEN"
	detail["g"] = g
	detail["moved"] = not moves.is_empty()
	if resolved_attack:
		record["category"] = "A"
		return
	var b_reason: String = ""
	if close["fled"]:
		b_reason = "huida"
	elif initial["staggered"] or close["staggered"]:
		b_reason = "aturdido"
	elif broken:
		b_reason = "moral_rota"
	elif (initial["offensives"] as Array).is_empty():
		b_reason = "sin_ofensiva"
	if b_reason != "":
		record["category"] = "B"
		detail["motivo"] = b_reason
		if b_reason == "sin_ofensiva":
			detail["no_utilizables"] = initial.get("unavailable", {})
		return
	if not g:
		record["category"] = "L"
		detail["tipo"] = analysis["l_type"]
		if analysis["l_type"] == "L3":
			detail["no_path"] = plan["reason"] == CombatMovementPlanner.REASON_NO_PATH
		return

	detail["ataque_no_seleccionado"] = bool(decision["attack_candidate"]) and not bool(decision["chosen_attack"])
	detail["ataque_rechazado"] = not rejected.is_empty()
	detail["rechazos"] = rejected
	if f:
		record["category"] = "D"
		var closing: Dictionary = (record["requests"] as Dictionary).get(close["request_id"], {})
		detail["reserva"] = String(closing.get("skill_id", "")) if bool(closing.get("reserve", false)) else ""
		return
	record["category"] = "P"
	var targets: Array = (analysis["g"] as Array).map(func(w: Dictionary) -> String: return w["opponent"])
	var sub: String = "objetivo_unico"
	if targets.has(plan["target"]):
		sub = "P_casilla" if bool(detail["moved"]) else "P_ruta"
	detail["tipo"] = sub
	detail["objetivo_planificador"] = plan["target"]
	detail["objetivos_atacables"] = targets
	var origin: Vector2i = _v(initial["actor_cell"])
	var distances: Dictionary = {}
	for opponent_id: String in initial["opponents"]:
		distances[opponent_id] = CombatBoardState.distance(origin, _v(initial["opponents"][opponent_id]["cell"]))
	var nearest: int = distances.values().min()
	var tied: Array = distances.keys().filter(func(id: String) -> bool: return distances[id] == nearest)
	detail["empate"] = tied.size() >= 2
	detail["atacable_empatado"] = tied.size() >= 2 and targets.any(func(id: String) -> bool: return tied.has(id))


## Recuentos de una lista de turnos, con las comprobaciones que deben dar 0.
static func count(turns: Array, unassigned: Array) -> Dictionary:
	var categories: Dictionary = {"A": 0, "B": 0, "L": 0, "P": 0, "D": 0, "X": 0}
	var details: Dictionary = {}
	var checks: Dictionary = {"a_sin_g": 0, "f_sin_g": 0, "p_ruta": 0, "p_casilla": 0,
		"replica_distinta": 0, "d_sin_explicacion": 0, "p_empate_atacable": 0, "desempate_sin_explicacion": 0}
	var total: Dictionary = {"turns": 0, "tie": {}, "tie_fallos": {}, "checks": checks}
	for turn: Dictionary in turns:
		var category: String = turn["category"]
		var detail: Dictionary = turn["detail"]
		categories[category] += 1
		var sub: String = String(detail.get("motivo", detail.get("tipo", "")))
		if sub != "":
			var key: String = "%s:%s" % [category, sub]
			details[key] = int(details.get(key, 0)) + 1
		_accumulate(total, turn)
		if category == "X":
			continue
		var analysis: Dictionary = turn["analysis"]
		var no_g: bool = (analysis["g"] as Array).is_empty()
		if category == "A" and no_g:
			checks["a_sin_g"] += 1
		if no_g and not (analysis["f"] as Array).is_empty():
			checks["f_sin_g"] += 1
		if sub == "P_ruta":
			checks["p_ruta"] += 1
		if sub == "P_casilla":
			checks["p_casilla"] += 1
		if category == "D" and not detail["ataque_no_seleccionado"] and not detail["ataque_rechazado"]:
			checks["d_sin_explicacion"] += 1
	var lost: Dictionary = {}
	for event: Dictionary in unassigned:
		lost[event["motivo"]] = int(lost.get(event["motivo"], 0)) + 1
	return {"turns": turns.size(), "categories": categories, "details": details, "checks": checks,
		"tie": total["tie"], "tie_fallos": total["tie_fallos"], "unassigned": lost}


## Lo que se cuenta en los dos modos: réplica, intervenciones y sus controles.
static func _accumulate(total: Dictionary, turn: Dictionary) -> void:
	var checks: Dictionary = total["checks"]
	var detail: Dictionary = turn["detail"]
	total["turns"] += 1
	if not bool(detail.get("replica_ok", true)):
		checks["replica_distinta"] += 1
	if bool(turn["initial"].get("tie_reachable", false)) and bool(detail.get("atacable_empatado", false)):
		checks["p_empate_atacable"] += 1
	if not turn.has("intervention"):
		return
	var found: Dictionary = turn["intervention"]
	total["tie"][found["type"]] = int(total["tie"].get(found["type"], 0)) + 1
	var failure: String = found["failure"]
	if failure == "":
		return
	total["tie_fallos"][failure] = int(total["tie_fallos"].get(failure, 0)) + 1
	if failure == "sin_explicacion":
		checks["desempate_sin_explicacion"] += 1
