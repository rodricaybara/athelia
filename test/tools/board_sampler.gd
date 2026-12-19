extends RefCounted

## BoardSampler — Muestreo OBSERVACIONAL del tablero durante un combate (M-2C.1a). SOLO PRUEBAS.
##
## Reúne lo que los eventos no dan: por turno de un actor con movimiento habilitado, su casilla,
## presupuesto, oponentes a alcance, acciones ofensivas utilizables y el motivo (spec M-2C §5.4);
## una instantánea compacta del tablero al empezar y al acabar, y las invariantes tras cada movimiento.
##
## Garantías:
##   - Solo LEE `Combat`/`Skills`/`Resources` por su API pública. No emite señales, no pide
##     movimientos ni acciones, no toca RNG, turnos, costes ni orden de ejecución.
##   - Se engancha a señales de EventBus como un observador más: al final de cada cambio de fase
##     (`turn_phase_changed`), al pedirse una acción (`combat_action_requested`, justo después de
##     mover y antes de actuar) y tras cada movimiento (`combatant_moved`).
##   - No escribe en los .jsonl de eventos: el ejecutor guarda el resultado en un fichero lateral.
##   - Se desactiva con `enabled = false` (o no instanciándolo): no conecta nada.
##
## Motivos de «turno sin objetivo a alcance» (solo si NO hay ningún oponente a alcance de ninguna
## acción ofensiva utilizable al terminar el movimiento):
##   no_offensive_action  el actor no tiene ninguna acción ofensiva utilizable (recursos, cooldown, desarme…)
##   no_target            no quedan oponentes con casilla
##   state_block          aturdido (staggered): no se puede mover
##   no_budget            sin presupuesto de movimiento restante
##   no_path              con presupuesto pero sin casilla alcanzable
##   approaching          se movió y aun así no llega (presupuesto insuficiente para este turno)
##   blocked              con presupuesto y casillas, no se movió (el planificador no acorta la distancia)

const PLAYER_ID: String = "player"
const MAX_TURNS_KEPT: int = 600

var enabled: bool = true

var _attached: bool = false
var _turns: Array = []
var _turn_keys: Dictionary = {}
var _violations: Array = []
var _moves_checked: int = 0
var _start: Dictionary = {}
var _end: Dictionary = {}
var _moves_this_turn: Dictionary = {}   # actor -> movimientos desde su última muestra
var _reasons: Dictionary = {}
var _counts: Dictionary = {}


func attach() -> void:
	if not enabled or _attached:
		return
	EventBus.turn_phase_changed.connect(_on_phase_changed)
	EventBus.combat_action_requested.connect(_on_action_requested)
	EventBus.combatant_moved.connect(_on_moved)
	_attached = true


func detach() -> void:
	if not _attached:
		return
	if EventBus.turn_phase_changed.is_connected(_on_phase_changed):
		EventBus.turn_phase_changed.disconnect(_on_phase_changed)
	if EventBus.combat_action_requested.is_connected(_on_action_requested):
		EventBus.combat_action_requested.disconnect(_on_action_requested)
	if EventBus.combatant_moved.is_connected(_on_moved):
		EventBus.combatant_moved.disconnect(_on_moved)
	_attached = false


func is_attached() -> bool:
	return _attached


## Prepara un combate nuevo (descarta lo anterior).
func begin() -> void:
	_turns = []
	_turn_keys = {}
	_violations = []
	_moves_checked = 0
	_start = {}
	_end = {}
	_moves_this_turn = {}
	_reasons = {}
	_counts = {"turns": 0, "turns_without_target": 0, "reserve_distance": 0, "reserve_no_offense": 0}


## Resultado del combate (instantáneas, muestras y violaciones). No toca nada del combate.
func finish() -> Dictionary:
	return {
		"counts": _counts.duplicate(),
		"without_target_by_reason": _reasons.duplicate(),
		"moves_checked": _moves_checked,
		"violations": _violations.duplicate(true),
		"violation_count": _violations.size(),
		"start": _start,
		"end": _end,
		"turns": _turns,
		"turns_truncated": _counts.get("turns", 0) > _turns.size(),
	}


## Resumen pequeño para runs.jsonl (sin el detalle por turno).
static func compact(full: Dictionary) -> Dictionary:
	return {
		"counts": full.get("counts", {}),
		"without_target_by_reason": full.get("without_target_by_reason", {}),
		"moves_checked": full.get("moves_checked", 0),
		"violation_count": full.get("violation_count", 0),
	}


# ================================================================ señales (solo lectura)

func _on_phase_changed(new_phase: int) -> void:
	if not GameLoop.is_in_combat():
		return
	_check_invariants("phase:%d" % new_phase)
	# Instantánea inicial: la primera vez que ya hay fichas colocadas. Final: el último cierre de
	# turno o de ronda (el combate puede acabar a mitad de ronda: es el último estado completo).
	if _start.is_empty() and Combat.get_cell(PLAYER_ID) != CombatBoardState.INVALID_CELL:
		_start = _snapshot()
	if new_phase == GameLoopSystem.TurnPhase.TURN_END or new_phase == GameLoopSystem.TurnPhase.ROUND_END:
		_end = _snapshot()
	# El protagonista se muestrea al entrar en PLAYER_ACTION_RESOLVE (ya movido, antes de actuar).
	if new_phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_RESOLVE:
		_sample_turn(PLAYER_ID, "player_resolve")


func _on_action_requested(action_data: Dictionary) -> void:
	if not GameLoop.is_in_combat():
		return
	var actor: String = String(action_data.get("actor", ""))
	if actor.is_empty() or actor == PLAYER_ID:
		return   # el protagonista se muestrea al entrar en PLAYER_ACTION_RESOLVE
	_sample_turn(actor, "ai_request")


func _on_moved(entity_id: String, _from: Vector2i, _to: Vector2i, _path: Array[Vector2i], _cost: int, _remaining: int) -> void:
	_moves_this_turn[entity_id] = int(_moves_this_turn.get(entity_id, 0)) + 1
	_moves_checked += 1
	_check_invariants("move:%s" % entity_id)


# ================================================================ lectura del tablero

func _ally_ids() -> Array[String]:
	return Combat.get_combatant_ids(CombatTags.SIDE_ALLY)


func _enemy_ids() -> Array[String]:
	return Combat.get_opponent_ids(PLAYER_ID)


func _is_alive_on_board(entity_id: String) -> bool:
	return not Combat.is_fallen(entity_id) and not Combat.is_fled(entity_id) and Combat.get_hp_ratio(entity_id) > 0.0


func _snapshot() -> Dictionary:
	var cells: Dictionary = {}
	for entity_id in _ally_ids() + _enemy_ids():
		var cell: Vector2i = Combat.get_cell(entity_id)
		cells[entity_id] = [cell.x, cell.y, snappedf(Combat.get_hp_ratio(entity_id), 0.01)]
	return {"round": GameLoop.round_number, "cells": cells}


## Dos fichas vivas en una casilla; un actor vivo sin casilla (salvo pendiente de colocar).
func _check_invariants(source: String) -> void:
	var seen: Dictionary = {}
	for entity_id in _ally_ids() + _enemy_ids():
		if not _is_alive_on_board(entity_id):
			continue
		var cell: Vector2i = Combat.get_cell(entity_id)
		if cell == CombatBoardState.INVALID_CELL:
			if not Combat.is_board_pending(entity_id):
				_violation("no_cell", source, [entity_id])
			continue
		if seen.has(cell):
			_violation("shared_cell", source, [seen[cell], entity_id])
		else:
			seen[cell] = entity_id


func _violation(kind: String, source: String, ids: Array) -> void:
	if _violations.size() < 50:
		_violations.append({"kind": kind, "source": source, "ids": ids, "round": GameLoop.round_number})
	else:
		_counts["violations_dropped"] = int(_counts.get("violations_dropped", 0)) + 1


## Muestra el turno de `actor_id` (una por actor y paso lógico). Solo para quien tiene movimiento
## habilitado: el protagonista si se le exige el alcance o se mueve; la IA según ai_movement_roles.
func _sample_turn(actor_id: String, source: String) -> void:
	var movement_enabled: bool = Combat.is_ai_movement_enabled(actor_id) if actor_id != PLAYER_ID \
			else (Combat.get_movement_points(PLAYER_ID) > 0)
	if not movement_enabled:
		return
	var key: String = "%s:%d" % [actor_id, GameLoop.get_turn_step_id()]
	if _turn_keys.has(key):
		return   # un rechazo vuelve a entrar en la fase: la misma oportunidad no se cuenta dos veces
	_turn_keys[key] = true

	var cell: Vector2i = Combat.get_cell(actor_id)
	var offensive: Array[Dictionary] = Combat.get_offensive_ranges(actor_id)
	var in_range: Array[String] = []
	for entry in offensive:
		for target_id in Combat.get_targets_in_range(actor_id, String(entry["skill_id"])):
			if not in_range.has(target_id):
				in_range.append(target_id)
	var budget_left: int = Combat.get_movement_left(actor_id)
	var moved: int = int(_moves_this_turn.get(actor_id, 0))
	_moves_this_turn[actor_id] = 0
	var reason: String = ""
	_counts["turns"] = int(_counts.get("turns", 0)) + 1
	if in_range.is_empty():
		reason = _reason_without_target(actor_id, offensive, budget_left, moved)
		_counts["turns_without_target"] = int(_counts.get("turns_without_target", 0)) + 1
		_reasons[reason] = int(_reasons.get(reason, 0)) + 1
		if reason == "no_offensive_action":
			_counts["reserve_no_offense"] = int(_counts.get("reserve_no_offense", 0)) + 1
		else:
			_counts["reserve_distance"] = int(_counts.get("reserve_distance", 0)) + 1   # candidata a reserva por distancia
	if _turns.size() < MAX_TURNS_KEPT:
		_turns.append({
			"actor": actor_id, "round": GameLoop.round_number, "step": GameLoop.get_turn_step_id(),
			"source": source, "cell": [cell.x, cell.y], "budget_left": budget_left, "moved": moved,
			"in_range": in_range, "offensive": offensive.size(), "reason": reason,
		})


func _reason_without_target(actor_id: String, offensive: Array[Dictionary], budget_left: int, moved: int) -> String:
	if offensive.is_empty():
		return "no_offensive_action"
	var opponents: Array[String] = Combat.get_opponent_ids(actor_id)
	var placed: int = 0
	for opponent_id in opponents:
		if Combat.get_cell(opponent_id) != CombatBoardState.INVALID_CELL:
			placed += 1
	if placed == 0:
		return "no_target"
	if Combat.has_buff(actor_id, "staggered"):
		return "state_block"
	if moved > 0:
		return "approaching"
	if budget_left <= 0:
		return "no_budget"
	if Combat.get_reachable_cells(actor_id).is_empty():
		return "no_path"
	return "blocked"
