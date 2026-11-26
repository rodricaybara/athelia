class_name TargetPicker
extends RefCounted

## TargetPicker — Objetivo preferido de un actor de IA (IA-1c, spec §5.3).
##
## Función PURA sobre el snapshot y el perfil: mismo snapshot + mismo estado del RNG de IA ⇒
## misma decisión. No consulta Combat (todo sale del snapshot congelado) y usa el RNG de IA
## SOLO para desempates reales: con un único candidato no se consume.
##
## No aplica `target_bonus` ni `decision_flexibility` (eso es puntuación, IA-2) ni elige skill:
## solo dice a quién.
##
## Resultado de pick():
##   { preference, preferred_id ("" si no hay), chosen_id ("" si no hay objetivos),
##     valid_targets [ids ordenados], tie (¿hubo sorteo?),
##     rng_state_before, rng_state_after }   # estados del RNG de IA como texto

const HP_RANK: Dictionary = {
	CombatTags.HP_BADLY_HURT: 0,
	CombatTags.HP_HURT: 1,
	CombatTags.HP_HEALTHY: 2,
}
const THREAT_RANK: Dictionary = {
	CombatTags.THREAT_LOW: 0,
	CombatTags.THREAT_MEDIUM: 1,
	CombatTags.THREAT_HIGH: 2,
}


## `attack_action_id` (opcional) limita las candidatas ofensivas a una skill concreta:
## en 1c los enemigos solo piden `basic_attack`, así que solo cuentan sus objetivos.
static func pick(snapshot: Dictionary, profile: BehaviorProfile, context: CombatAIContext, attack_action_id: String = "", fallback_draw: bool = true) -> Dictionary:
	var state_before: String = context.rng_state_string() if context != null else ""
	var valid: Array[String] = valid_targets(snapshot, attack_action_id)
	var preference: StringName = profile.target_preference if profile != null else &"none"

	var tie: bool = false
	var preferred: String = ""
	var chosen: String = ""

	if not valid.is_empty():
		var outcome: Dictionary = _preferred(snapshot, preference, valid, context)
		preferred = String(outcome["id"])
		tie = bool(outcome["drew"])
		chosen = preferred
		if chosen.is_empty() and fallback_draw:   # IA-2a: el evaluador no necesita chosen_id
			# Decisión 2-A: sin preferido, uno de los válidos (uniforme; sin consumo si solo hay uno).
			chosen = String(_draw(valid, context))
			tie = valid.size() > 1

	return {
		"preference": String(preference),
		"preferred_id": preferred,
		"chosen_id": chosen,
		"valid_targets": valid,
		"tie": tie,
		"rng_state_before": state_before,
		"rng_state_after": context.rng_state_string() if context != null else "",
	}


## Objetivos de las candidatas ofensivas (etiqueta `attack` con objetivo), sin repetidos y
## ordenados por id. Combat ya excluye 0 PV, huidos y fuera del combate: no se mira `hp_state`.
static func valid_targets(snapshot: Dictionary, attack_action_id: String = "") -> Array[String]:
	var result: Array[String] = []
	for candidate in snapshot.get("candidates", []):
		if not (candidate.get("tags", []) as Array).has(CombatTags.TAG_ATTACK):
			continue
		if not attack_action_id.is_empty() and String(candidate.get("action_id", "")) != attack_action_id:
			continue
		for target_id in candidate.get("target_ids", []):
			var id_text: String = String(target_id)
			if not result.has(id_text):
				result.append(id_text)
	result.sort()
	return result


# ---------------------------------------------------------------- internos

## {id: String ("" = sin preferido), drew: bool}
static func _preferred(snapshot: Dictionary, preference: StringName, valid: Array[String], context: CombatAIContext) -> Dictionary:
	match preference:
		&"weakest":
			return _extreme(snapshot, valid, "hp_state", HP_RANK, false, context)
		&"most_dangerous":
			return _extreme(snapshot, valid, "threat", THREAT_RANK, true, context)
		&"last_attacker":
			var attacker: String = String((snapshot.get("self", {}) as Dictionary).get("last_attacker_id", ""))
			if not attacker.is_empty() and valid.has(attacker):
				return {"id": attacker, "drew": false}
			return {"id": "", "drew": false}   # no se sustituye por otro
		&"random":
			return {"id": String(_draw(valid, context)), "drew": valid.size() > 1}
		_:
			return {"id": "", "drew": false}   # none


## Entre `valid`, los de menor (o mayor) rango de `field` en las entradas de `opponents`;
## si hay empate, sorteo con el RNG de IA.
static func _extreme(snapshot: Dictionary, valid: Array[String], field: String, ranks: Dictionary, highest: bool, context: CombatAIContext) -> Dictionary:
	var by_id: Dictionary = {}
	for entry in snapshot.get("opponents", []):
		by_id[String(entry.get("id", ""))] = entry

	var best_rank: int = -1 if highest else 99
	var best: Array[String] = []
	for target_id in valid:
		var entry: Dictionary = by_id.get(target_id, {})
		var rank: int = int(ranks.get(StringName(String(entry.get(field, ""))), 0))
		if (highest and rank > best_rank) or (not highest and rank < best_rank):
			best_rank = rank
			best = [target_id]
		elif rank == best_rank:
			best.append(target_id)
	return {"id": String(_draw(best, context)), "drew": best.size() > 1}


## Elige uno: una opción no consume RNG. Sin contexto, la primera (orden canónico).
static func _draw(options: Array, context: CombatAIContext) -> String:
	if options.is_empty():
		return ""
	if context == null or options.size() == 1:
		return String(options[0])
	return String(context.pick_one(options))
