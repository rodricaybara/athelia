class_name CombatAI
extends RefCounted

## CombatAI — Evaluador de acciones de la IA de combate (IA-2a, spec 5).
##
## Estático y PURO: entradas = snapshot congelado + perfil + contexto de IA (RNG). No consulta
## Combat, no muta el snapshot y no usa el RNG global. Mismo snapshot + mismo perfil + mismo
## estado del RNG de IA ⇒ misma decisión.
##
##   score = Σ peso_i · C_i + target_bonus + order_bonus + survival_bonus      (C_i en 0..1)
##
## No calcula daño, éxito ni coste: usa lo que entrega Combat en cada candidata y solo lo
## normaliza. Las escalas salen de ai_scales.json (AIScales) y los pesos del perfil.
## `order_bonus` es siempre 0 en IA-2 y `ally_in_danger` está inactiva (no entra en el desglose).

## Consideraciones activas, en el orden en que se suman y se registran.
const CONSIDERATIONS: Array[StringName] = [
	&"expected_damage", &"target_vulnerability", &"threat_level",
	&"self_risk", &"resource_cost", &"action_utility",
]
## Etiquetas que reciben `survival_bonus` (spec 5.4).
const SURVIVAL_TAGS: Array[StringName] = [
	CombatTags.TAG_DEFENSE, CombatTags.TAG_RECOVER, CombatTags.TAG_FLEE,
]
## Tolerancia para empates con decimales (spec 5.5).
const TOLERANCE: float = 0.000001

static var _warnings: Dictionary = {}   # clave -> mensaje (cada aviso sale una sola vez)


# ===================================================================== API

## Decisión completa: preferido + puntuación + sorteo. Devuelve los datos del evento
## `decision` (spec 11.3). `chosen` queda vacío si no hay candidatas.
static func decide(snapshot: Dictionary, profile: BehaviorProfile, context: CombatAIContext) -> Dictionary:
	var used: BehaviorProfile = profile if profile != null else BehaviorProfile.make_safe_default()
	var state_before: String = context.rng_state_string() if context != null else ""
	# El preferido se calcula una vez por decisión; sin sorteo de reserva (el evaluador no usa chosen_id).
	var target: Dictionary = TargetPicker.pick(snapshot, used, context, "", false)
	var preferred_id: String = String(target["preferred_id"])
	var scored: Array = evaluate(snapshot, used, preferred_id)
	var outcome: Dictionary = pick(scored, used.decision_flexibility, context)

	var chosen: Dictionary = {}
	var entry: Dictionary = outcome["chosen"]
	if not entry.is_empty():
		chosen = {
			"action_id": entry["action_id"],
			"target_ids": (entry["target_ids"] as Array).duplicate(),
			"score": entry["score"],
		}

	return {
		"actor_id": String(snapshot.get("actor_id", "")),
		"profile_id": String(used.id),
		"morale_state": null,   # IA-4
		"rng_state_before": state_before,
		"rng_state_after": context.rng_state_string() if context != null else "",
		"snapshot_summary": _summary(snapshot),
		"preference": String(target["preference"]),
		"preferred_id": preferred_id,
		"preferred_tie": bool(target["tie"]),
		"reference_damage": resolve_reference_damage(used),
		"candidates": scored,
		"flexibility": outcome["flexibility"],
		"eligibles": outcome["eligibles"],
		"drew": outcome["drew"],
		"roll": outcome["roll"],
		"chosen": chosen,
	}


## Candidatas puntuadas con su desglose, en orden canónico (action_id, target_ids[0]).
## `_order` queda reservado para las órdenes de Mira (IA-3).
static func evaluate(snapshot: Dictionary, profile: BehaviorProfile, preferred_id: String, _order: Dictionary = {}) -> Array:
	var used: BehaviorProfile = profile if profile != null else BehaviorProfile.make_safe_default()
	var candidates: Array = []
	candidates.append_array(snapshot.get("candidates", []))   # copia: el original está congelado
	candidates.sort_custom(_canonical_before)

	var reference: float = resolve_reference_damage(used)
	var scored: Array = []
	for candidate in candidates:
		scored.append(_score(snapshot, candidate, used, preferred_id, reference))
	return scored


## Selección ponderada (spec 5.5). `scored` llega en orden canónico, que es el desempate.
## Con una sola elegible no hay sorteo ni se consume el RNG.
static func pick(scored: Array, flexibility: float, context: CombatAIContext) -> Dictionary:
	var margin: float = maxf(flexibility, 0.0) if is_finite(flexibility) else 0.0
	var result: Dictionary = {
		"chosen": {},
		"flexibility": margin,
		"eligibles": [],
		"drew": false,
		"roll": null,
		"rng_state_before": context.rng_state_string() if context != null else "",
		"rng_state_after": context.rng_state_string() if context != null else "",
	}
	if scored.is_empty():
		return result

	var order: Array = range(scored.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var score_a: float = scored[a]["score"]
		var score_b: float = scored[b]["score"]
		if score_a != score_b:
			return score_a > score_b
		return a < b
	)

	var floor_value: float = float(scored[order[0]]["score"]) - margin
	var pool: Array = []
	var weights: Array[float] = []
	var total: float = 0.0
	for index in order:
		var entry: Dictionary = scored[index]
		var score: float = entry["score"]
		if score < floor_value - TOLERANCE:
			break
		var weight: float = (score - floor_value) + 1.0
		pool.append(entry)
		weights.append(weight)
		total += weight

	var eligibles: Array = []
	for i in pool.size():
		eligibles.append({
			"action_id": pool[i]["action_id"],
			"target_ids": (pool[i]["target_ids"] as Array).duplicate(),
			"score": pool[i]["score"],
			"weight": weights[i],
			"probability": weights[i] / total,
		})
	result["eligibles"] = eligibles

	if pool.size() == 1 or context == null:
		result["chosen"] = pool[0]
		return result

	var roll: float = context.rng.randf() * total
	var remaining: float = roll
	var chosen: Dictionary = pool[pool.size() - 1]
	for i in pool.size():
		remaining -= weights[i]
		if remaining <= 0.0:
			chosen = pool[i]
			break
	result["chosen"] = chosen
	result["drew"] = true
	result["roll"] = roll
	result["rng_state_after"] = context.rng_state_string()
	return result


## reference_damage del perfil; 0 = el valor por defecto de ai_scales.json.
static func resolve_reference_damage(profile: BehaviorProfile) -> float:
	var value: float = profile.reference_damage if profile != null else 0.0
	if value <= 0.0:
		value = float(AIScales.get_value("reference_damage_default", 0.0))
	if value <= 0.0 or not is_finite(value):
		_warn_once("reference_damage", "reference_damage no es un número positivo: daño y utilidad valdrán 0")
		return 0.0
	return value


## Avisos emitidos desde el último reset_warnings() (para pruebas).
static func get_warnings() -> Array:
	return _warnings.keys()


static func reset_warnings() -> void:
	_warnings.clear()


# ================================================================ internos

static func _canonical_before(a: Dictionary, b: Dictionary) -> bool:
	var action_a: String = String(a.get("action_id", ""))
	var action_b: String = String(b.get("action_id", ""))
	if action_a != action_b:
		return action_a < action_b
	return _first_target(a) < _first_target(b)


static func _first_target(candidate: Dictionary) -> String:
	var targets: Array = candidate.get("target_ids", [])
	return "" if targets.is_empty() else String(targets[0])


static func _score(snapshot: Dictionary, candidate: Dictionary, profile: BehaviorProfile, preferred_id: String, reference: float) -> Dictionary:
	var action_id: String = String(candidate.get("action_id", ""))
	var targets: Array = candidate.get("target_ids", [])
	var tags: Array = candidate.get("tags", [])
	var self_data: Dictionary = snapshot.get("self", {})

	var damage: Variant = _finite(candidate, "expected_damage", action_id)
	var effect: Variant = _finite(candidate, "effect_estimate", action_id)
	var parts: Dictionary = {
		&"expected_damage": _scaled(damage, reference),
		&"target_vulnerability": _vulnerability(snapshot, candidate),
		&"threat_level": _threat(snapshot, targets),
		&"self_risk": _self_risk(self_data, tags),
		&"resource_cost": _cost(self_data, candidate, action_id),
		&"action_utility": _utility(effect, reference, action_id),
	}

	var terms: Dictionary = {}
	var score: float = 0.0
	for id in CONSIDERATIONS:
		var part: Dictionary = parts[id]
		var weight: float = _weight(profile, id)
		var contribution: float = weight * float(part["normalized"])
		terms[String(id)] = {
			"raw": part["raw"],
			"ref": part["ref"],
			"normalized": part["normalized"],
			"weight": weight,
			"contribution": contribution,
		}
		score += contribution

	# Una sola vez por candidata, tenga los objetivos que tenga.
	var target_bonus: float = 0.0
	if not preferred_id.is_empty() and targets.has(preferred_id):
		target_bonus = profile.target_bonus
	var order_bonus: float = 0.0   # IA-3
	var survival_bonus: float = 0.0
	if _hp_ratio(self_data) < profile.survival_threshold and _has_any(tags, SURVIVAL_TAGS):
		survival_bonus = profile.survival_bonus
	score += target_bonus
	score += order_bonus
	score += survival_bonus

	return {
		"action_id": action_id,
		"target_ids": targets.duplicate(),
		"tags": tags.duplicate(),
		"success_chance": _finite(candidate, "success_chance", action_id),
		"expected_damage": damage,
		"kill_possible": bool(candidate.get("kill_possible", false)),
		"effect_estimate": effect,
		"terms": terms,
		"target_bonus": target_bonus,
		"order_bonus": order_bonus,
		"survival_bonus": survival_bonus,
		"score": score,
	}


static func _part(raw: Variant, ref: Variant, normalized: float) -> Dictionary:
	return {"raw": raw, "ref": ref, "normalized": clampf(normalized, 0.0, 1.0)}


static func _scaled(value: Variant, reference: float) -> Dictionary:
	if value == null or reference <= 0.0:
		return _part(value, reference, 0.0)
	return _part(value, reference, float(value) / reference)


static func _utility(effect: Variant, reference: float, action_id: String) -> Dictionary:
	if effect != null and float(effect) < 0.0:
		_warn_once("negative_effect", "effect_estimate negativo en '%s': se corta a 0 (error de datos)" % action_id)
	return _scaled(effect, reference)


## El mayor cociente coste / recurso actual. Recurso a 0 (o ausente) con coste > 0 → 1.
static func _cost(self_data: Dictionary, candidate: Dictionary, action_id: String) -> Dictionary:
	var costs: Dictionary = candidate.get("costs", {})
	var resources: Dictionary = self_data.get("resources", {})
	var keys: Array = costs.keys()
	keys.sort()
	var worst: float = 0.0
	var raw: float = 0.0
	var ref: Variant = null
	for key in keys:
		var cost: float = float(costs[key])
		if not is_finite(cost) or cost <= 0.0:
			continue
		var resource_id: String = String(key)
		var ratio: float = 1.0
		var current: Variant = null
		if resources.has(resource_id):
			var amount: float = float(resources[resource_id])
			current = amount
			if amount > 0.0:
				ratio = minf(cost / amount, 1.0)
		else:
			_warn_once("missing_resource:%s" % resource_id, "'%s' cuesta '%s', que el snapshot no trae: coste máximo" % [action_id, resource_id])
		if ratio > worst:
			worst = ratio
			raw = cost
			ref = current
	return _part(raw, ref, worst)


## Indefensión u oportunidad de remate (no PV bajos). Sin objetivo → 0.
static func _vulnerability(snapshot: Dictionary, candidate: Dictionary) -> Dictionary:
	var targets: Array = candidate.get("target_ids", [])
	if targets.is_empty():
		return _part(null, null, 0.0)
	var kill: bool = bool(candidate.get("kill_possible", false))
	var full_list: Array = AIScales.get_value("vulnerability.full_conditions", [])
	var partial_list: Array = AIScales.get_value("vulnerability.partial_conditions", [])
	var full_value: float = float(AIScales.get_value("vulnerability.full", 0.0))
	var partial_value: float = float(AIScales.get_value("vulnerability.partial", 0.0))

	var seen: Array[String] = []
	var value: float = full_value if kill else 0.0
	for target_id in targets:
		for condition in _entry(snapshot, String(target_id)).get("conditions", []):
			var name: String = String(condition)
			seen.append(name)
			if full_list.has(name):
				value = maxf(value, full_value)
			elif partial_list.has(name):
				value = maxf(value, partial_value)
	return _part({"kill_possible": kill, "conditions": seen}, null, value)


static func _threat(snapshot: Dictionary, targets: Array) -> Dictionary:
	var raw: Variant = null
	var value: float = 0.0
	for target_id in targets:
		var level: String = String(_entry(snapshot, String(target_id)).get("threat", ""))
		var level_value: float = float(AIScales.get_value("threat_level_value.%s" % level, 0.0))
		if raw == null or level_value > value:
			raw = level
			value = level_value
	return _part(raw, null, value)


## (1 − hp_ratio) × el mayor factor entre las etiquetas de la candidata (`costly` no cuenta).
static func _self_risk(self_data: Dictionary, tags: Array) -> Dictionary:
	var hp_ratio: float = _hp_ratio(self_data)
	var factor: float = 0.0
	for tag in tags:
		factor = maxf(factor, float(AIScales.get_value("self_risk_factor.%s" % String(tag), 0.0)))
	return _part(hp_ratio, factor, (1.0 - hp_ratio) * factor)


## Sin dato o no finito → 1 (sin riesgo y sin supervivencia).
static func _hp_ratio(self_data: Dictionary) -> float:
	var value: float = float(self_data.get("hp_ratio", 1.0))
	return clampf(value, 0.0, 1.0) if is_finite(value) else 1.0


## Entrada aparente de un objetivo (rival o aliado); {} si no está.
static func _entry(snapshot: Dictionary, entity_id: String) -> Dictionary:
	for group in ["opponents", "allies"]:
		for entry in snapshot.get(group, []):
			if String(entry.get("id", "")) == entity_id:
				return entry
	return {}


## Número de la candidata, o null si no es finito (así sale en el log).
static func _finite(candidate: Dictionary, field: String, action_id: String) -> Variant:
	var value: float = float(candidate.get(field, 0.0))
	if is_finite(value):
		return value
	_warn_once("non_finite_%s" % field, "%s no finito en '%s': se trata como 0" % [field, action_id])
	return null


static func _weight(profile: BehaviorProfile, id: StringName) -> float:
	var value: float = float(profile.weights.get(String(id), profile.weights.get(id, 0.0)))
	return value if is_finite(value) else 0.0


static func _has_any(tags: Array, wanted: Array[StringName]) -> bool:
	for tag in wanted:
		if tags.has(tag):
			return true
	return false


static func _summary(snapshot: Dictionary) -> Dictionary:
	var self_data: Dictionary = snapshot.get("self", {})
	return {
		"hp_ratio": self_data.get("hp_ratio", null),
		"hp_state": String(self_data.get("hp_state", "")),
		"resources": (self_data.get("resources", {}) as Dictionary).duplicate(true),
		"conditions": (self_data.get("conditions", []) as Array).duplicate(),
		"last_attacker_id": String(self_data.get("last_attacker_id", "")),
		"opponents": (snapshot.get("opponents", []) as Array).duplicate(true),
	}


static func _warn_once(key: String, message: String) -> void:
	if _warnings.has(key):
		return
	_warnings[key] = message
	push_warning("[CombatAI] %s" % message)
