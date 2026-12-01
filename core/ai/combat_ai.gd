class_name CombatAI
extends RefCounted

## CombatAI — Evaluador de acciones de la IA de combate (IA-2a/2b, spec 5).
##
## Estático y PURO: entradas = snapshot congelado + perfil + contexto de IA (RNG). No consulta
## Combat, no muta el snapshot y no usa el RNG global. Mismo snapshot + mismo perfil + mismo
## estado del RNG de IA ⇒ misma decisión.
##
##   score = Σ peso_i · C_i + target_bonus + order_bonus + survival_bonus      (C_i en 0..1)
##
## No calcula daño, éxito ni coste: usa lo que entrega Combat en cada candidata y solo lo
## normaliza. Las escalas salen de ai_scales.json (AIScales) y los pesos del perfil.
## IA-3a: `order_bonus` = magnitud de la orden (ai_scales `orders`) × `obedience`, solo en las
## candidatas que marca CombatOrders. La orden nunca elimina candidatas. Los enemigos no tienen
## orden (0). `ally_in_danger` sigue inactiva (no entra en el desglose).
## IA-4a: `flee` solo ocurre por moral. BROKEN con `can_flee` huye fuera del sorteo
## (`kind: "morale_flee"`); en cualquier otro caso las candidatas `flee` no se puntúan. SHAKEN
## (y BROKEN que no huye) multiplica términos ofensivos y defensivos y suma flexibilidad.

## Consideraciones activas, en el orden en que se suman y se registran.
const CONSIDERATIONS: Array[StringName] = [
	&"expected_damage", &"target_vulnerability", &"threat_level",
	&"self_risk", &"resource_cost", &"action_utility",
]
## Etiquetas que reciben `survival_bonus` (spec 5.4).
const SURVIVAL_TAGS: Array[StringName] = [
	CombatTags.TAG_DEFENSE, CombatTags.TAG_RECOVER, CombatTags.TAG_FLEE,
]
## IA-4a — Qué contribuciones toca cada multiplicador de SHAKEN.
const OFFENSIVE_TERMS: Array[StringName] = [&"expected_damage", &"target_vulnerability"]
const DEFENSIVE_TERMS: Array[StringName] = [&"self_risk"]
const KIND_EVALUATOR: String = "evaluator"
const KIND_MORALE_FLEE: String = "morale_flee"
const DISCARD_NO_EFFECT: String = "no_effect"
const DISCARD_FLEE_NOT_BROKEN: String = "flee_not_broken"
const DISCARD_CANNOT_FLEE: String = "cannot_flee"
## Tolerancia para empates con decimales (spec 5.5).
const TOLERANCE: float = 0.000001

## IA-2b — true: quien decide imprime el bloque completo (format_decision); false: una línea.
static var verbose: bool = true

static var _warnings: Dictionary = {}   # clave -> mensaje (cada aviso sale una sola vez)


# ===================================================================== API

## Decisión completa: preferido + puntuación + sorteo. Devuelve los datos del evento
## `decision` (spec 11.3). `chosen` queda vacío si no hay candidatas.
## IA-2b: `previous_preferred_id` (reintentos) se conserva mientras siga siendo un objetivo
## válido, sin consumir RNG. Las candidatas de recuperar o defender sin efecto no se
## puntúan y salen en `discarded`.
## IA-3a: `order_id` (&"" = sin orden) se resuelve DESPUÉS del descarte; el resultado lleva
## `order_id`, `order_applicable`, `order_reason` y `order_value` (lo que suma a cada marcada).
## IA-4a: `morale_state` (&"" = sin moral) y `kind`; las `flee` no usadas salen en `discarded`.
static func decide(snapshot: Dictionary, profile: BehaviorProfile, context: CombatAIContext, previous_preferred_id: String = "", order_id: StringName = &"", morale_state: StringName = &"") -> Dictionary:
	var used: BehaviorProfile = profile if profile != null else BehaviorProfile.make_safe_default()
	var state_before: String = context.rng_state_string() if context != null else ""
	var broken: bool = morale_state == CombatAIState.MORALE_BROKEN
	if broken and used.can_flee:
		var flee: Dictionary = _flee_candidate(snapshot)
		if not flee.is_empty():
			return _flee_decision(snapshot, used, flee, state_before, context)
	var valid: Array[String] = TargetPicker.valid_targets(snapshot)
	var preference: String = String(used.target_preference)
	var preferred_id: String = previous_preferred_id
	var preferred_kept: bool = not previous_preferred_id.is_empty() and valid.has(previous_preferred_id)
	var preferred_tie: bool = false
	if not preferred_kept:
		# El preferido se calcula una vez por decisión; sin sorteo de reserva (el evaluador no usa chosen_id).
		var target: Dictionary = TargetPicker.pick(snapshot, used, context, "", false)
		preferred_id = String(target["preferred_id"])
		preferred_tie = bool(target["tie"])

	var kept_candidates: Array = []
	var discarded: Array = []
	for candidate in snapshot.get("candidates", []):
		var reason: String = ""
		if (candidate.get("tags", []) as Array).has(CombatTags.TAG_FLEE):
			reason = DISCARD_CANNOT_FLEE if broken and not used.can_flee else DISCARD_FLEE_NOT_BROKEN
		elif _has_no_effect(candidate):
			reason = DISCARD_NO_EFFECT
		if reason.is_empty():
			kept_candidates.append(candidate)
			continue
		discarded.append({
			"action_id": String(candidate.get("action_id", "")),
			"target_ids": (candidate.get("target_ids", []) as Array).duplicate(),
			"effect_estimate": candidate.get("effect_estimate", 0.0),
			"reason": reason,
		})
	var working: Dictionary = snapshot.duplicate()   # superficial: el original no se toca
	working["candidates"] = kept_candidates

	var order: Dictionary = _resolve_order(order_id, used, working, kept_candidates)
	var modifiers: Dictionary = resolve_morale_modifiers(used, morale_state)
	var scored: Array = evaluate(working, used, preferred_id, order, modifiers)
	var flexibility: float = used.decision_flexibility + float(modifiers.get("flexibility_add", 0.0))
	var outcome: Dictionary = pick(scored, flexibility, context)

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
		"kind": KIND_EVALUATOR,
		"morale_state": _morale_text(morale_state),
		"morale_modifiers": modifiers,
		"rng_state_before": state_before,
		"rng_state_after": context.rng_state_string() if context != null else "",
		"snapshot_summary": _summary(snapshot),
		"preference": preference,
		"preferred_id": preferred_id,
		"preferred_tie": preferred_tie,
		"preferred_kept": preferred_kept,
		"valid_targets": valid,
		"discarded": discarded,
		"reference_damage": resolve_reference_damage(used),
		"order_id": String(order.get("order_id", &"")),
		"order_applicable": bool(order.get("applicable", false)),
		"order_reason": String(order.get("reason", CombatOrders.REASON_NO_ORDER)),
		"order_value": float(order.get("bonus", 0.0)),
		"candidates": scored,
		"flexibility": outcome["flexibility"],
		"eligibles": outcome["eligibles"],
		"drew": outcome["drew"],
		"roll": outcome["roll"],
		"chosen": chosen,
	}


## Candidatas puntuadas con su desglose, en orden canónico (action_id, target_ids[0]).
## `order` es una orden ya resuelta (CombatOrders.resolve() más `bonus`); {} = sin orden.
static func evaluate(snapshot: Dictionary, profile: BehaviorProfile, preferred_id: String, order: Dictionary = {}, modifiers: Dictionary = {}) -> Array:
	var used: BehaviorProfile = profile if profile != null else BehaviorProfile.make_safe_default()
	var candidates: Array = []
	candidates.append_array(snapshot.get("candidates", []))   # copia: el original está congelado
	candidates.sort_custom(_canonical_before)

	var ref_value: float = resolve_reference_damage(used)
	var scored: Array = []
	for candidate in candidates:
		scored.append(_score(snapshot, candidate, used, preferred_id, ref_value, order, modifiers))
	return scored


## IA-4a — Modificadores que tocan a este estado de moral: {} en STEADY y sin moral. Salen de
## `morale.shaken_modifiers`; lo que el perfil no declare no modifica nada.
static func resolve_morale_modifiers(profile: BehaviorProfile, morale_state: StringName) -> Dictionary:
	if morale_state != CombatAIState.MORALE_SHAKEN and morale_state != CombatAIState.MORALE_BROKEN:
		return {}
	var declared: Dictionary = profile.morale.get("shaken_modifiers", {})
	if declared.is_empty():
		return {}
	return {
		"offensive_mult": float(declared.get("offensive_mult", 1.0)),
		"defensive_mult": float(declared.get("defensive_mult", 1.0)),
		"flexibility_add": float(declared.get("flexibility_add", 0.0)),
	}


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


## IA-2b — Bloque de consola de una decisión (spec 11). Puro: sale del mismo diccionario que
## se registra en el log. `header` identifica ronda, actor y decisión.
static func format_decision(decision: Dictionary, header: String) -> String:
	var lines: Array[String] = []
	lines.append("%s perfil=%s preferido=%s%s" % [
		header, decision.get("profile_id", ""), _short_id(String(decision.get("preferred_id", ""))),
		" (conservado)" if bool(decision.get("preferred_kept", false)) else "",
	])
	var morale: Variant = decision.get("morale_state", null)
	if morale != null and String(morale) != String(CombatAIState.MORALE_STEADY):
		lines[0] += " moral=%s" % String(morale)
	if String(decision.get("kind", "")) == KIND_MORALE_FLEE:
		lines.append("  Huida por moral (sin puntuar ni sortear): %s" % _label(decision.get("chosen", {})))
		return "\n".join(lines)
	var order_text: String = String(decision.get("order_id", ""))
	if not order_text.is_empty():
		if bool(decision.get("order_applicable", false)):
			lines[0] += " orden=%s (%+.1f)" % [order_text, float(decision.get("order_value", 0.0))]
		else:
			lines[0] += " orden=%s (sin efecto: %s)" % [order_text, decision.get("order_reason", "")]

	var scores: Array[String] = []
	for entry in decision.get("candidates", []):
		scores.append("%s=%.2f" % [_label(entry), float(entry["score"])])
	lines.append("  Candidatas: %s" % ("  ".join(scores) if not scores.is_empty() else "ninguna"))
	for entry in decision.get("discarded", []):
		lines.append("  Descartada (%s): %s" % [_discard_text(String(entry.get("reason", ""))), _label(entry)])

	var chosen: Dictionary = decision.get("chosen", {})
	if chosen.is_empty():
		lines.append("  Sin acción elegible")
		return "\n".join(lines)

	var best: float = -INF
	var names: Array[String] = []
	var total_weight: float = 0.0
	for eligible in decision.get("eligibles", []):
		best = maxf(best, float(eligible["score"]))
		total_weight += float(eligible["weight"])
		names.append("%s %.1f%%" % [_label(eligible), 100.0 * float(eligible["probability"])])
	lines.append("  Mejor: %.2f · flexibilidad: %.1f · elegibles: %s" % [best, float(decision.get("flexibility", 0.0)), ", ".join(names)])

	if bool(decision.get("drew", false)):
		lines.append("  Sorteo: %s (roll=%.3f de %.3f)" % [_label(chosen), float(decision["roll"]), total_weight])
	else:
		lines.append("  Sin sorteo: %s" % _label(chosen))

	for entry in decision.get("candidates", []):
		if String(entry["action_id"]) != String(chosen["action_id"]) or ",".join(entry["target_ids"]) != ",".join(chosen["target_ids"]):
			continue
		var parts: Array[String] = []
		for id in CONSIDERATIONS:
			var contribution: float = entry["terms"][String(id)]["contribution"]
			if not is_zero_approx(contribution):
				parts.append("%s %+.2f" % [id, contribution])
		for bonus in ["target_bonus", "order_bonus", "survival_bonus"]:
			if not is_zero_approx(float(entry[bonus])):
				parts.append("%s %+.2f" % [bonus, float(entry[bonus])])
		parts.append("total %.2f" % float(entry["score"]))
		lines.append("  Desglose %s: %s" % [_label(chosen), " | ".join(parts)])
		break
	return "\n".join(lines)


## Avisos emitidos desde el último reset_warnings() (para pruebas).
static func get_warnings() -> Array:
	return _warnings.keys()


static func reset_warnings() -> void:
	_warnings.clear()


# ================================================================ internos

static func _discard_text(reason: String) -> String:
	match reason:
		DISCARD_FLEE_NOT_BROKEN:
			return "sin moral rota"
		DISCARD_CANNOT_FLEE:
			return "no puede huir"
	return "sin efecto"


## null para los actores sin moral (Variant: sin ternario tipado).
static func _morale_text(morale_state: StringName) -> Variant:
	var text: Variant = null
	if morale_state != &"":
		text = String(morale_state)
	return text


## Primera candidata SELF de huida en orden canónico; {} si el actor no puede usar ninguna.
static func _flee_candidate(snapshot: Dictionary) -> Dictionary:
	var found: Array = []
	for candidate in snapshot.get("candidates", []):
		if (candidate.get("tags", []) as Array).has(CombatTags.TAG_FLEE) and (candidate.get("target_ids", []) as Array).is_empty():
			found.append(candidate)
	if found.is_empty():
		return {}
	found.sort_custom(_canonical_before)
	return found[0]


## Decisión de huida: mismas claves que una evaluada, sin puntuar ni consumir RNG.
static func _flee_decision(snapshot: Dictionary, profile: BehaviorProfile, flee: Dictionary, state_before: String, context: CombatAIContext) -> Dictionary:
	return {
		"actor_id": String(snapshot.get("actor_id", "")),
		"profile_id": String(profile.id),
		"kind": KIND_MORALE_FLEE,
		"morale_state": String(CombatAIState.MORALE_BROKEN),
		"morale_modifiers": {},
		"rng_state_before": state_before,
		"rng_state_after": context.rng_state_string() if context != null else "",
		"snapshot_summary": _summary(snapshot),
		"preference": String(profile.target_preference),
		"preferred_id": "",
		"preferred_tie": false,
		"preferred_kept": false,
		"valid_targets": TargetPicker.valid_targets(snapshot),
		"discarded": [],
		"reference_damage": resolve_reference_damage(profile),
		"order_id": "",
		"order_applicable": false,
		"order_reason": String(CombatOrders.REASON_NO_ORDER),
		"order_value": 0.0,
		"candidates": [],
		"flexibility": 0.0,
		"eligibles": [],
		"drew": false,
		"roll": null,
		"chosen": {"action_id": String(flee.get("action_id", "")), "target_ids": [], "score": null},
	}


## IA-2b — Recuperar o defender que no aporta nada (p. ej. recuperar con la estamina llena).
## `flee` queda fuera: su effect_estimate es 0 por diseño. Un ataque nunca se descarta.
static func _has_no_effect(candidate: Dictionary) -> bool:
	var tags: Array = candidate.get("tags", [])
	if tags.has(CombatTags.TAG_ATTACK) or tags.has(CombatTags.TAG_FLEE):
		return false
	if not (tags.has(CombatTags.TAG_RECOVER) or tags.has(CombatTags.TAG_DEFENSE)):
		return false
	var effect: float = float(candidate.get("effect_estimate", 0.0))
	return is_finite(effect) and effect <= 0.0


## "skill.enemy.heavy_attack" + ["player"] → "heavy_attack→player"
static func _label(entry: Dictionary) -> String:
	var text: String = String(entry.get("action_id", "")).get_extension()
	var targets: Array = entry.get("target_ids", [])
	if not targets.is_empty():
		text += "→%s" % String(targets[0])
	return text


static func _short_id(text: String) -> String:
	return text if not text.is_empty() else "-"

static func _canonical_before(a: Dictionary, b: Dictionary) -> bool:
	var action_a: String = String(a.get("action_id", ""))
	var action_b: String = String(b.get("action_id", ""))
	if action_a != action_b:
		return action_a < action_b
	return _first_target(a) < _first_target(b)


static func _first_target(candidate: Dictionary) -> String:
	var targets: Array = candidate.get("target_ids", [])
	return "" if targets.is_empty() else String(targets[0])


## Orden resuelta con su `bonus`, o {} si el actor no tiene orden.
static func _resolve_order(order_id: StringName, profile: BehaviorProfile, snapshot: Dictionary, candidates: Array) -> Dictionary:
	if order_id == &"":
		return {}
	var order: Dictionary = CombatOrders.resolve(order_id, snapshot, candidates)
	var bonus: float = 0.0
	if bool(order["applicable"]):
		bonus = CombatOrders.get_scale(order["order_id"]) * profile.obedience
	order["bonus"] = bonus
	return order


static func _score(snapshot: Dictionary, candidate: Dictionary, profile: BehaviorProfile, preferred_id: String, ref_value: float, order: Dictionary, modifiers: Dictionary = {}) -> Dictionary:
	var action_id: String = String(candidate.get("action_id", ""))
	var targets: Array = candidate.get("target_ids", [])
	var tags: Array = candidate.get("tags", [])
	var self_data: Dictionary = snapshot.get("self", {})

	var damage: Variant = _finite(candidate, "expected_damage", action_id)
	var effect: Variant = _finite(candidate, "effect_estimate", action_id)
	var parts: Dictionary = {
		&"expected_damage": _scaled(damage, ref_value),
		&"target_vulnerability": _vulnerability(snapshot, candidate),
		&"threat_level": _threat(snapshot, targets),
		&"self_risk": _self_risk(self_data, tags),
		&"resource_cost": _cost(self_data, candidate, action_id),
		&"action_utility": _utility(effect, ref_value, action_id),
	}

	var terms: Dictionary = {}
	var score: float = 0.0
	for id in CONSIDERATIONS:
		var part: Dictionary = parts[id]
		var weight: float = _weight(profile, id)
		var contribution: float = weight * float(part["normalized"])
		var term: Dictionary = {
			"raw": part["raw"],
			"ref": part["ref"],
			"normalized": part["normalized"],
			"weight": weight,
		}
		# IA-4a — el término se registra ya multiplicado y dice por cuánto.
		var mult_key: String = ""
		if OFFENSIVE_TERMS.has(id):
			mult_key = "offensive_mult"
		elif DEFENSIVE_TERMS.has(id):
			mult_key = "defensive_mult"
		if not mult_key.is_empty() and modifiers.has(mult_key):
			term["morale_mult"] = float(modifiers[mult_key])
			contribution *= float(modifiers[mult_key])
		term["contribution"] = contribution
		terms[String(id)] = term
		score += contribution

	# Una sola vez por candidata, tenga los objetivos que tenga.
	var target_bonus: float = 0.0
	if not preferred_id.is_empty() and targets.has(preferred_id):
		target_bonus = profile.target_bonus
	var order_bonus: float = 0.0
	if CombatOrders.matches(order, candidate):
		order_bonus = float(order.get("bonus", 0.0))
	var survival_bonus: float = 0.0
	if _hp_ratio(self_data) < profile.survival_threshold and _has_any(tags, SURVIVAL_TAGS):
		survival_bonus = profile.survival_bonus * float(modifiers.get("defensive_mult", 1.0))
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


static func _scaled(value: Variant, ref_value: float) -> Dictionary:
	if value == null or ref_value <= 0.0:
		return _part(value, ref_value, 0.0)
	return _part(value, ref_value, float(value) / ref_value)


static func _utility(effect: Variant, ref_value: float, action_id: String) -> Dictionary:
	if effect != null and float(effect) < 0.0:
		_warn_once("negative_effect", "effect_estimate negativo en '%s': se corta a 0 (error de datos)" % action_id)
	return _scaled(effect, ref_value)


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
