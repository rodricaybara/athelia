class_name MoraleModel
extends RefCounted

## MoraleModel — Moral de UN enemigo (IA-4a, spec §9).
##
## Estático y PURO: recibe los datos ya recogidos; no consulta Combat, no usa RNG, no emite
## señales y no modifica sus entradas. Todas las magnitudes salen del bloque `morale` del perfil.
##
##   moral = base − Σ eventos procesados − tramo de salud (solo el peor) − condiciones activas
##
## Estados (con histéresis): STEADY → SHAKEN al bajar de `shaken_enter`; vuelve a STEADY al
## superar `shaken_exit`; BROKEN al llegar a `broken` o menos y ya no sale.

const EVENT_ALLY_DIED: String = "ally_died"
const EVENT_LEADER_DIED: String = "leader_died"
const EVENT_BIG_HIT: String = "big_hit_taken"
const CONDITION_OUTNUMBERED: String = "outnumbered"
## Spec §9: valor por defecto si el perfil no declara `big_hit_pct`.
const DEFAULT_BIG_HIT_PCT: float = 25.0


## inputs: {"events": Array de "<tipo>:<id_origen>", "hp_ratio": float, "conditions": Array}.
## Devuelve {applicable, value, state, penalties: {events, health, conditions}, events,
## conditions, transition: {from, to} | null}. Sin configuración: applicable=false y STEADY.
static func evaluate(morale_config: Dictionary, inputs: Dictionary, previous_state: StringName) -> Dictionary:
	if morale_config.is_empty():
		return {
			"applicable": false, "value": 0.0, "state": CombatAIState.MORALE_STEADY,
			"penalties": {"events": 0.0, "health": 0.0, "conditions": 0.0},
			"events": [], "conditions": [], "transition": null,
		}

	var weights: Dictionary = morale_config.get("events", {})
	var events: Array[String] = []
	var events_penalty: float = 0.0
	for raw_id in inputs.get("events", []):
		var event_id: String = String(raw_id)
		var kind: String = event_id.get_slice(":", 0)
		if events.has(event_id) or not weights.has(kind):
			continue
		events.append(event_id)
		events_penalty += float(weights[kind])
	events.sort()

	var health_penalty: float = _health_penalty(morale_config, float(inputs.get("hp_ratio", 1.0)))

	var condition_weights: Dictionary = morale_config.get("conditions", {})
	var conditions: Array[String] = []
	var conditions_penalty: float = 0.0
	for raw_name in inputs.get("conditions", []):
		var name: String = String(raw_name)
		if conditions.has(name) or not condition_weights.has(name):
			continue
		conditions.append(name)
		conditions_penalty += float(condition_weights[name])
	conditions.sort()

	var value: float = float(morale_config.get("base", 100.0)) - events_penalty - health_penalty - conditions_penalty
	var state: StringName = next_state(morale_config.get("thresholds", {}), value, previous_state)
	var transition: Variant = null
	if state != previous_state:
		transition = {"from": String(previous_state), "to": String(state)}

	return {
		"applicable": true, "value": value, "state": state,
		"penalties": {"events": events_penalty, "health": health_penalty, "conditions": conditions_penalty},
		"events": events, "conditions": conditions, "transition": transition,
	}


static func next_state(thresholds: Dictionary, value: float, previous_state: StringName) -> StringName:
	if previous_state == CombatAIState.MORALE_BROKEN:
		return CombatAIState.MORALE_BROKEN
	if value <= float(thresholds.get("broken", -INF)):
		return CombatAIState.MORALE_BROKEN
	if previous_state == CombatAIState.MORALE_SHAKEN:
		if value > float(thresholds.get("shaken_exit", INF)):
			return CombatAIState.MORALE_STEADY
		return CombatAIState.MORALE_SHAKEN
	if value < float(thresholds.get("shaken_enter", -INF)):
		return CombatAIState.MORALE_SHAKEN
	return CombatAIState.MORALE_STEADY


## ¿Es un golpe grande? `damage` frente al % de los PV máximos del golpeado.
static func is_big_hit(morale_config: Dictionary, damage: float, max_hp: float) -> bool:
	if morale_config.is_empty() or max_hp <= 0.0 or damage <= 0.0:
		return false
	var pct: float = float(morale_config.get("big_hit_pct", DEFAULT_BIG_HIT_PCT))
	return damage >= max_hp * pct / 100.0


## `outnumbered` (decisión 8-A): menos aliados activos (él incluido) que oponentes en pie.
static func is_outnumbered(active_allies: int, standing_opponents: int) -> bool:
	return active_allies < standing_opponents


## Tramos excluyentes: la mayor penalización entre los alcanzados (sin depender del orden).
static func _health_penalty(morale_config: Dictionary, hp_ratio: float) -> float:
	var penalty: float = 0.0
	for tier in morale_config.get("health_tiers", []):
		if hp_ratio < float(tier.get("below", 0.0)):
			penalty = maxf(penalty, float(tier.get("penalty", 0.0)))
	return penalty
