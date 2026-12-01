class_name CombatAIState
extends RefCounted

## CombatAIState — Estado de IA de UN combatiente durante UN combate (IA-1a).
##
## Vive lo que dura el combate y no entra en el guardado. Usa el perfil y la orden activa
## (IA-3a) y la moral (IA-4a, solo enemigos con bloque `morale`).
## El último atacante NO vive aquí: lo registra Combat.

const MORALE_STEADY: StringName = &"STEADY"
const MORALE_SHAKEN: StringName = &"SHAKEN"
const MORALE_BROKEN: StringName = &"BROKEN"

var entity_id: String = ""
## Id que se pidió (puede ser &"" o inexistente); `profile.id` es el que se aplicó.
var requested_profile_id: StringName = &""
## Duplicado independiente: modificarlo no toca el registry ni a otros combatientes.
var profile: BehaviorProfile = null
var used_fallback: bool = false

## IA-3a: orden activa de un companion (CombatOrders). &"" = sin orden (enemigos).
var active_order: StringName = &""
## IA-4a — Sucesos anotados por MoraleTracker: "<tipo>:<id_origen>" -> true.
var processed_morale_events: Dictionary = {}
## IA-4a — Estado y último valor calculado (sin bloque `morale` no se usan).
var morale_state: StringName = MORALE_STEADY
var morale_value: float = 0.0


static func create(p_entity_id: String, p_profile_id: StringName, warn_missing: bool = true) -> CombatAIState:
	var state: CombatAIState = new()
	state.entity_id = p_entity_id
	state.requested_profile_id = p_profile_id
	state.profile = BehaviorProfileRegistry.get_profile(p_profile_id, warn_missing)
	state.used_fallback = state.profile.id != p_profile_id
	if not state.profile.morale.is_empty():
		state.morale_value = float(state.profile.morale.get("base", 100.0))
	return state


## Una línea para el log de registro del combate.
func describe() -> String:
	var origin: String = "perfil %s" % String(profile.id)
	if used_fallback:
		origin += " [seguro: se pidió '%s']" % String(requested_profile_id)
	return "%s → %s, %s" % [entity_id, origin, profile.summary()]
