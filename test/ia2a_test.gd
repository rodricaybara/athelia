extends Node
## Test IA-2a: CombatAI (consideraciones, puntuación, selección ponderada, determinismo y contratos).
## Ejecutar: abrir test/ia2a_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## Salida esperada que NO es un fallo: EXACTAMENTE 4 advertencias «[CombatAI] …» en
## Depurador → Errores, provocadas a propósito en el bloque A (effect_estimate negativo,
## expected_damage no finito, effect_estimate no finito y recurso «focus» ausente).
## Ningún error y ninguna otra advertencia.

const SCANNED_FILES: Array[String] = [
	"res://core/ai/combat_ai.gd",
	"res://core/ai/target_picker.gd",
	"res://core/ai/combat_orders.gd",
]
const BASIC: String = "skill.enemy.basic_attack"
const HEAVY: String = "skill.enemy.heavy_attack"
const DEFEND: String = "skill.enemy.defend"
const RECOVER: String = "skill.enemy.recover"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-2a TEST ===")
	AIScales.reload()
	CombatAI.reset_warnings()
	var errors: Array[String] = AIScales.validate()
	_check(errors.is_empty(), "ai_scales.json válido %s" % str(errors))
	_test_a_considerations()
	_test_b_scoring()
	_test_c_selection()
	_test_d_determinism()
	_test_e_contracts()
	_test_f_probe_replay()
	print("=== IA-2a: %d OK, %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _near(a: float, b: float, tolerance: float = 0.0001) -> bool:
	return absf(a - b) <= tolerance


func _cand(action: String, targets: Array, tags: Array, costs: Dictionary = {}, damage: float = 0.0, effect: float = 0.0, kill: bool = false) -> Dictionary:
	var ids: Array[String] = []
	ids.assign(targets)
	var typed_tags: Array[StringName] = []
	typed_tags.assign(tags)
	var total: float = 0.0
	for value in costs.values():
		total += float(value)
	return {
		"action_id": action, "target_ids": ids, "tags": typed_tags,
		"costs": costs.duplicate(), "resource_cost": total,
		"success_chance": 0.5, "expected_damage": damage,
		"kill_possible": kill, "effect_estimate": effect,
	}


func _opp(id: String, threat: StringName = &"high", conditions: Array = []) -> Dictionary:
	var typed: Array[StringName] = []
	typed.assign(conditions)
	return {"id": id, "hp_state": &"healthy", "threat": threat, "conditions": typed, "targetable": true}


func _snap(candidates: Array, hp_ratio: float = 1.0, stamina: float = 45.0, opponents: Array = []) -> Dictionary:
	var rivals: Array = opponents
	if rivals.is_empty():
		rivals = [_opp("companion_mira"), _opp("player")]
	var snapshot: Dictionary = {
		"actor_id": "ia2a_actor",
		"self": {
			"id": "ia2a_actor", "hp_ratio": hp_ratio, "hp_state": &"healthy",
			"resources": {"health": 60.0 * hp_ratio, "stamina": stamina},
			"conditions": [], "last_attacker_id": "",
		},
		"allies": [],
		"opponents": rivals,
		"candidates": candidates,
	}
	CombatSnapshot.deep_freeze(snapshot)
	return snapshot


func _profile(values: Array, preference: StringName, bonus: float, flex: float, threshold: float, survival: float) -> BehaviorProfile:
	var p := BehaviorProfile.new()
	p.id = &"ia2a_profile"
	p.weights = {
		"expected_damage": values[0], "target_vulnerability": values[1], "threat_level": values[2],
		"self_risk": values[3], "resource_cost": values[4], "action_utility": values[5],
	}
	p.target_preference = preference
	p.target_bonus = bonus
	p.decision_flexibility = flex
	p.survival_threshold = threshold
	p.survival_bonus = survival
	return p


func _soldier() -> BehaviorProfile:
	return _profile([10.0, 5.0, 4.0, -8.0, -3.0, 5.0], &"most_dangerous", 8.0, 5.0, 0.25, 6.0)


func _beast() -> BehaviorProfile:
	return _profile([12.0, 3.0, 0.0, -2.0, -1.0, 2.0], &"random", 4.0, 15.0, 0.2, 4.0)


func _ctx(seed_value: int = 7) -> CombatAIContext:
	var c := CombatAIContext.new()
	c.set_seed(seed_value)
	return c


func _find(scored: Array, action: String, target: String = "") -> Dictionary:
	for entry in scored:
		var ids: Array = entry["target_ids"]
		var first: String = "" if ids.is_empty() else String(ids[0])
		if entry["action_id"] == action and first == target:
			return entry
	return {}


func _norm(entry: Dictionary, term: String) -> float:
	return float(entry["terms"][term]["normalized"])


## Primera (única) candidata evaluada con el perfil soldado.
func _one(candidate: Dictionary, hp_ratio: float = 1.0, stamina: float = 45.0, opponents: Array = []) -> Dictionary:
	return CombatAI.evaluate(_snap([candidate], hp_ratio, stamina, opponents), _soldier(), "")[0]


func _scored(values: Array) -> Array:
	var result: Array = []
	for i in values.size():
		result.append({"action_id": "a%d" % i, "target_ids": [], "score": float(values[i])})
	return result


# ============================================================ A — consideraciones

func _test_a_considerations() -> void:
	print("-- A: consideraciones")
	var attack: Array = [CombatTags.TAG_ATTACK]
	_check(_near(_norm(_one(_cand(BASIC, ["player"], attack, {}, 5.0)), "expected_damage"), 0.5), "daño 5 / ref 10 = 0,5")
	_check(_near(_norm(_one(_cand(BASIC, ["player"], attack, {}, 9999.0)), "expected_damage"), 1.0), "daño enorme se corta a 1")
	_check(_near(_norm(_one(_cand(BASIC, ["player"], attack, {}, -3.0)), "expected_damage"), 0.0), "daño negativo se corta a 0")

	var own_ref: BehaviorProfile = _soldier()
	own_ref.reference_damage = 20.0
	var with_ref: Dictionary = CombatAI.evaluate(_snap([_cand(BASIC, ["player"], attack, {}, 5.0)]), own_ref, "")[0]
	_check(_near(_norm(with_ref, "expected_damage"), 0.25), "reference_damage del perfil manda sobre el global")

	var heavy: Dictionary = _cand(HEAVY, ["player"], attack, {"stamina": 15.0})
	_check(_near(_norm(_one(heavy, 1.0, 45.0), "resource_cost"), 15.0 / 45.0), "coste 15 / estamina 45")
	_check(_near(_norm(_one(heavy, 1.0, 0.0), "resource_cost"), 1.0), "recurso 0 con coste → 1, sin dividir por cero")
	_check(_near(_norm(_one(heavy, 1.0, 5.0), "resource_cost"), 1.0), "coste mayor que el recurso se corta a 1")
	_check(_near(_norm(_one(_cand(BASIC, ["player"], attack), 1.0, 0.0), "resource_cost"), 0.0), "sin coste y recurso 0 → 0")
	var two: Dictionary = _cand(HEAVY, ["player"], attack, {"stamina": 9.0, "health": 30.0})
	_check(_near(_norm(_one(two, 1.0, 45.0), "resource_cost"), 0.5), "varios recursos: el mayor cociente")

	var defend: Array = [CombatTags.TAG_DEFENSE]
	_check(_near(_norm(_one(_cand(DEFEND, [], defend, {}, 0.0, 4.0)), "action_utility"), 0.4), "efecto 4 / ref 10 = 0,4")
	_check(_near(_norm(_one(_cand(DEFEND, [], defend, {}, 0.0, 20.231)), "action_utility"), 1.0), "efecto grande se corta a 1")

	var no_target: Dictionary = _one(_cand(DEFEND, [], defend, {}, 0.0, 4.0, true))
	_check(_near(_norm(no_target, "target_vulnerability"), 0.0) and _near(_norm(no_target, "threat_level"), 0.0), "sin objetivo: vulnerabilidad y amenaza 0")

	var hit: Dictionary = _cand(BASIC, ["player"], attack)
	var cases: Array = [["incapacitated", 1.0], ["staggered", 1.0], ["bleeding", 0.5], ["disarmed", 0.5], ["damage_reduction", 0.0]]
	for case in cases:
		var rival: Array = [_opp("player", &"high", [StringName(case[0])])]
		_check(_near(_norm(_one(hit, 1.0, 45.0, rival), "target_vulnerability"), float(case[1])), "vulnerabilidad con %s = %.1f" % [case[0], case[1]])
	_check(_near(_norm(_one(_cand(BASIC, ["player"], attack, {}, 1.0, 0.0, true)), "target_vulnerability"), 1.0), "kill_possible = 1")

	for case in [[&"low", 0.33], [&"medium", 0.66], [&"high", 1.0]]:
		_check(_near(_norm(_one(hit, 1.0, 45.0, [_opp("player", case[0])]), "threat_level"), float(case[1])), "amenaza %s = %.2f" % [case[0], case[1]])

	_check(_near(_norm(_one(hit, 0.4), "self_risk"), 0.6), "self_risk ataque con 40 % de PV = 0,6")
	_check(_near(_norm(_one(_cand(RECOVER, [], [CombatTags.TAG_RECOVER]), 0.4), "self_risk"), 0.3), "self_risk recuperar = 0,3")
	_check(_near(_norm(_one(_cand(DEFEND, [], defend), 0.4), "self_risk"), 0.12), "self_risk defender = 0,12")
	var mixed: Dictionary = _cand(HEAVY, ["player"], [CombatTags.TAG_DEFENSE, CombatTags.TAG_ATTACK, CombatTags.TAG_COSTLY])
	_check(_near(_norm(_one(mixed, 0.5), "self_risk"), 0.5), "varias etiquetas: el factor mayor")
	_check(not (_one(hit)["terms"] as Dictionary).has("ally_in_danger"), "ally_in_danger no entra en el desglose")

	print("  (a continuación, 4 advertencias provocadas a propósito)")
	var negative: Dictionary = _one(_cand(DEFEND, [], defend, {}, 0.0, -5.0))
	_one(_cand(RECOVER, [], [CombatTags.TAG_RECOVER], {}, 0.0, -1.0))
	_check(_near(_norm(negative, "action_utility"), 0.0), "effect_estimate negativo → 0")
	var nan_damage: Dictionary = _one(_cand(BASIC, ["player"], attack, {}, NAN))
	_check(nan_damage["terms"]["expected_damage"]["raw"] == null and is_finite(nan_damage["score"]), "daño NaN → raw null y puntuación finita")
	var inf_effect: Dictionary = _one(_cand(DEFEND, [], defend, {}, 0.0, INF))
	_check(inf_effect["effect_estimate"] == null and _near(_norm(inf_effect, "action_utility"), 0.0), "efecto INF → null y 0")
	var unknown: Dictionary = _one(_cand(HEAVY, ["player"], attack, {"focus": 5.0}))
	_check(_near(_norm(unknown, "resource_cost"), 1.0), "recurso ausente del snapshot → coste 1")
	_check(CombatAI.get_warnings().size() == 4, "cada aviso sale una sola vez (4 claves)")


# ================================================================ B — puntuación

func _mixed_candidates() -> Array:
	var attack: Array = [CombatTags.TAG_ATTACK]
	return [
		_cand(BASIC, ["companion_mira"], attack, {}, 3.0),
		_cand(BASIC, ["player"], attack, {}, 3.0),
		_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], {"stamina": 10.0}, 0.0, 6.0),
		_cand(HEAVY, ["companion_mira"], attack, {"stamina": 15.0}, 5.0),
		_cand(HEAVY, ["player"], attack, {"stamina": 15.0}, 5.0),
		_cand(RECOVER, [], [CombatTags.TAG_RECOVER], {}, 0.0, 5.0),
	]


func _test_b_scoring() -> void:
	print("-- B: puntuación")
	var scored: Array = CombatAI.evaluate(_snap(_mixed_candidates(), 0.2), _soldier(), "player")
	var exact: bool = true
	for entry in scored:
		var total: float = 0.0
		for id in CombatAI.CONSIDERATIONS:
			total += float(entry["terms"][String(id)]["contribution"])
		total += float(entry["target_bonus"])
		total += float(entry["order_bonus"])
		total += float(entry["survival_bonus"])
		exact = exact and total == float(entry["score"])
	_check(exact, "el desglose suma el total exacto en todas las candidatas")

	_check(float(_find(scored, BASIC, "player")["target_bonus"]) == 8.0 and float(_find(scored, HEAVY, "player")["target_bonus"]) == 8.0, "dos candidatas contra el preferido: cada una el bonus una vez")
	_check(float(_find(scored, BASIC, "companion_mira")["target_bonus"]) == 0.0 and float(_find(scored, DEFEND)["target_bonus"]) == 0.0, "sin bonus fuera del preferido")
	var nobody: Array = CombatAI.evaluate(_snap(_mixed_candidates()), _soldier(), "")
	_check(nobody.all(func(e: Dictionary) -> bool: return float(e["target_bonus"]) == 0.0), "sin preferido nadie recibe target_bonus")

	_check(float(_find(scored, DEFEND)["survival_bonus"]) == 6.0 and float(_find(scored, RECOVER)["survival_bonus"]) == 6.0, "survival_bonus en defender y recuperar bajo el umbral")
	_check(float(_find(scored, BASIC, "player")["survival_bonus"]) == 0.0, "los ataques no reciben survival_bonus")
	var at_threshold: Array = CombatAI.evaluate(_snap(_mixed_candidates(), 0.25), _soldier(), "player")
	_check(float(_find(at_threshold, DEFEND)["survival_bonus"]) == 0.0, "en el umbral exacto no hay survival_bonus")
	_check(scored.all(func(e: Dictionary) -> bool: return float(e["order_bonus"]) == 0.0), "order_bonus = 0")

	var no_weights := BehaviorProfile.new()
	no_weights.target_bonus = 0.0
	var flat: Array = CombatAI.evaluate(_snap(_mixed_candidates()), no_weights, "")
	_check(flat.all(func(e: Dictionary) -> bool: return float(e["score"]) == 0.0), "perfil sin pesos: todo puntúa 0")


# ================================================================ C — selección

func _test_c_selection() -> void:
	print("-- C: selección")
	var ctx: CombatAIContext = _ctx()
	var before: String = ctx.rng_state_string()
	var single: Dictionary = CombatAI.pick(_scored([4.0]), 10.0, ctx)
	_check(single["chosen"]["action_id"] == "a0" and ctx.rng_state_string() == before, "una sola candidata: elegida sin consumir RNG")
	var unique_best: bool = true
	for i in 200:
		unique_best = unique_best and CombatAI.pick(_scored([3.0, 9.0, 8.9]), 0.0, ctx)["chosen"]["action_id"] == "a1"
	_check(unique_best and ctx.rng_state_string() == before, "flexibilidad 0 con mejor única: siempre esa, sin sorteo")

	var first: Array = []
	var second: Array = []
	var ctx_a: CombatAIContext = _ctx(99)
	var ctx_b: CombatAIContext = _ctx(99)
	for i in 100:
		first.append(CombatAI.pick(_scored([10.0, 9.0, 10.0]), 0.0, ctx_a)["chosen"]["action_id"])
		second.append(CombatAI.pick(_scored([10.0, 9.0, 10.0]), 0.0, ctx_b)["chosen"]["action_id"])
	_check(first.has("a0") and first.has("a2") and not first.has("a1"), "flexibilidad 0 con empate: solo las empatadas")
	_check(first == second, "empate reproducible con la misma semilla")
	var equal: Dictionary = CombatAI.pick(_scored([5.0, 5.0, 5.0]), 5.0, _ctx())
	_check(equal["eligibles"].size() == 3 and not (equal["chosen"] as Dictionary).is_empty(), "puntuaciones iguales: selección válida")

	var counts: Dictionary = {"a0": 0, "a1": 0, "a2": 0, "a3": 0}
	var big: CombatAIContext = _ctx(1234)
	var samples: int = 20000
	for i in samples:
		var id: String = CombatAI.pick(_scored([20.0, 18.0, 15.0, 12.0]), 5.0, big)["chosen"]["action_id"]
		counts[id] += 1
	var shares: Array = [float(counts["a0"]) / samples, float(counts["a1"]) / samples, float(counts["a2"]) / samples]
	print("        reparto 20/18/15/12: %.3f / %.3f / %.3f / %d" % [shares[0], shares[1], shares[2], counts["a3"]])
	_check(_near(shares[0], 0.545, 0.015) and _near(shares[1], 0.364, 0.015) and _near(shares[2], 0.091, 0.01) and counts["a3"] == 0, "20/18/15/12 con flexibilidad 5 → 54,5 / 36,4 / 9,1 %")

	var drawn: Dictionary = CombatAI.pick(_scored([2.0, 2.0]), 0.0, _ctx())
	_check(drawn["drew"] and drawn["roll"] != null and drawn["rng_state_before"] != drawn["rng_state_after"], "el sorteo registra tirada y estados del RNG")
	_check((CombatAI.pick([], 5.0, _ctx())["chosen"] as Dictionary).is_empty(), "sin candidatas: elegida vacía")


# ============================================================ D — determinismo

func _test_d_determinism() -> void:
	print("-- D: determinismo")
	var snapshot: Dictionary = _snap(_mixed_candidates())
	var a: Dictionary = CombatAI.decide(snapshot, _beast(), _ctx(55))
	var b: Dictionary = CombatAI.decide(snapshot, _beast(), _ctx(55))
	_check(str(a) == str(b), "mismo snapshot + mismo RNG ⇒ misma decisión completa")

	var reversed: Array = _mixed_candidates()
	reversed.reverse()
	var c: Dictionary = CombatAI.decide(_snap(reversed), _beast(), _ctx(55))
	_check(str(a) == str(c), "candidatas barajadas: mismo resultado")

	var healthy: Dictionary = CombatAI.decide(_snap(_mixed_candidates(), 1.0), _soldier(), _ctx(3))
	var dying: Dictionary = CombatAI.decide(_snap(_mixed_candidates(), 0.1), _soldier(), _ctx(3))
	_check(float(_find(healthy["candidates"], DEFEND)["score"]) != float(_find(dying["candidates"], DEFEND)["score"]), "misma ficha, otra situación: cambia la puntuación")
	var legal: bool = true
	for decision in [a, healthy, dying]:
		var chosen: Dictionary = decision["chosen"]
		var ids: Array = chosen["target_ids"]
		legal = legal and not _find(decision["candidates"], chosen["action_id"], "" if ids.is_empty() else String(ids[0])).is_empty()
	_check(legal, "la elegida siempre es una candidata")

	var only_self: Dictionary = CombatAI.decide(_snap([_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], {}, 0.0, 4.0)]), _soldier(), _ctx())
	_check(only_self["preferred_id"] == "" and only_self["chosen"]["action_id"] == DEFEND, "sin objetivos válidos no se ataca")
	_check(only_self["rng_state_before"] == only_self["rng_state_after"], "decisión forzada: no consume RNG")
	_check((CombatAI.decide(_snap([]), _soldier(), _ctx())["chosen"] as Dictionary).is_empty(), "snapshot sin candidatas: chosen vacío")

	var none: BehaviorProfile = _soldier()
	none.target_preference = &"none"
	var ctx: CombatAIContext = _ctx()
	var before: String = ctx.rng_state_string()
	var quiet: Dictionary = TargetPicker.pick(snapshot, none, ctx, "", false)
	_check(quiet["chosen_id"] == "" and ctx.rng_state_string() == before, "TargetPicker sin sorteo de reserva no consume RNG")
	var loud: Dictionary = TargetPicker.pick(snapshot, none, ctx)
	_check(loud["chosen_id"] != "" and ctx.rng_state_string() != before, "TargetPicker por defecto se comporta como en IA-1c")


# ================================================================ E — contratos

func _test_e_contracts() -> void:
	print("-- E: contratos")
	var snapshot: Dictionary = _snap(_mixed_candidates(), 0.2)
	var before: String = str(snapshot)
	CombatAI.decide(snapshot, _soldier(), _ctx())
	_check(CombatSnapshot.is_deep_frozen(snapshot) and str(snapshot) == before, "el snapshot no se muta y sigue congelado")

	var private_access: RegEx = RegEx.create_from_string("[A-Za-z0-9_\\)\\]]\\._[A-Za-z]")
	var global_rng: RegEx = RegEx.create_from_string("(^|[^.A-Za-z0-9_])(randf|randi|randf_range|randi_range|randomize)\\(")
	var combat_access: RegEx = RegEx.create_from_string("\\bCombat\\.")
	var offenders: Array[String] = []
	for path in SCANNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty():
			offenders.append("%s no legible" % path)
			continue
		var line_no: int = 0
		for line in text.split("\n"):
			line_no += 1
			var code: String = line.split("#")[0]
			if private_access.search(code) != null:
				offenders.append("%s:%d miembro privado" % [path.get_file(), line_no])
			if global_rng.search(code) != null:
				offenders.append("%s:%d RNG global" % [path.get_file(), line_no])
			if combat_access.search(code) != null:
				offenders.append("%s:%d consulta Combat" % [path.get_file(), line_no])
		if text.contains("Color("):
			offenders.append("%s Color(" % path.get_file())
		if text.contains("TEMPORAL IA-2"):
			offenders.append("%s TEMPORAL" % path.get_file())
	if not offenders.is_empty():
		print("        ", offenders)
	_check(offenders.is_empty(), "sin Combat, miembros privados, RNG global, Color( ni marcas temporales")


# ================================================ F — réplica de la sonda de Fase 0

func _print_breakdown(title: String, decision: Dictionary) -> void:
	print("        ", title, " · preferido=", decision["preferred_id"], " · flexibilidad=", decision["flexibility"])
	for entry in decision["candidates"]:
		var parts: Array[String] = []
		for id in CombatAI.CONSIDERATIONS:
			var contribution: float = entry["terms"][String(id)]["contribution"]
			if not is_zero_approx(contribution):
				parts.append("%s %+.2f" % [id, contribution])
		if float(entry["target_bonus"]) != 0.0:
			parts.append("objetivo %+.2f" % entry["target_bonus"])
		print("          %-26s %-18s total %6.2f | %s" % [entry["action_id"], str(entry["target_ids"]), entry["score"], " | ".join(parts)])
	for e in decision["eligibles"]:
		print("          elegible %s %s: %.1f %%" % [e["action_id"], str(e["target_ids"]), 100.0 * float(e["probability"])])


func _test_f_probe_replay() -> void:
	print("-- F: candidatas reales de la sonda (guerrero y lobo, ronda 1)")
	var attack: Array = [CombatTags.TAG_ATTACK]
	var warrior: Array = [
		_cand(BASIC, ["companion_mira"], attack, {}, 0.55),
		_cand(BASIC, ["player"], attack, {}, 0.55),
		_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], {"stamina": 10.0}, 0.0, 20.231),
		_cand(HEAVY, ["companion_mira"], attack, {"stamina": 15.0}, 0.736),
		_cand(HEAVY, ["player"], attack, {"stamina": 15.0}, 0.736),
	]
	var snapshot: Dictionary = _snap(warrior, 1.0, 45.0)
	var scored: Array = CombatAI.evaluate(snapshot, _soldier(), "player")
	_check(_near(_find(scored, BASIC, "player")["score"], 12.55), "guerrero: basic → player = 12,55")
	_check(_near(_find(scored, HEAVY, "player")["score"], 11.736), "guerrero: heavy → player = 11,74")
	_check(_near(_find(scored, DEFEND)["score"], 4.333333), "guerrero: defend = 4,33")
	_print_breakdown("guerrero (soldier)", CombatAI.decide(snapshot, _soldier(), _ctx(1)))

	var tags_heavy: Array = [CombatTags.TAG_ATTACK, CombatTags.TAG_COSTLY]
	var wolf: Array = [
		_cand(BASIC, ["companion_mira"], attack, {}, 0.5),
		_cand(BASIC, ["player"], attack, {}, 0.5),
		_cand(HEAVY, ["companion_mira"], tags_heavy, {"stamina": 15.0}, 0.619),
		_cand(HEAVY, ["player"], tags_heavy, {"stamina": 15.0}, 0.619),
		_cand(RECOVER, [], [CombatTags.TAG_RECOVER]),
	]
	_print_breakdown("lobo (beast)", CombatAI.decide(_snap(wolf, 1.0, 35.0), _beast(), _ctx(1)))
