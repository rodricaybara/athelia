extends Node
## Test IA-2b: descarte de acciones sin efecto, preferido conservado, pesos reales de los
## perfiles, evento `decision` en el .jsonl, bloque de consola y contratos.
## Ejecutar: abrir test/ia2b_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## No debe aparecer ningún error ni advertencia en Depurador → Errores.
## Fuera de alcance (se valida en partida real): EnemyAI contra GameLoop/Combat.

const TMP_DIR: String = "user://logs/ia2b_test_tmp"
const BASIC: String = "skill.enemy.basic_attack"
const HEAVY: String = "skill.enemy.heavy_attack"
const DEFEND: String = "skill.enemy.defend"
const RECOVER: String = "skill.enemy.recover"
const FLEE: String = "skill.enemy.flee"

## Spec IA-2 §4.2, en el orden de CombatAI.CONSIDERATIONS.
const EXPECTED_WEIGHTS: Dictionary = {
	"beast": [12.0, 3.0, 0.0, -2.0, -1.0, 2.0],
	"bandit": [10.0, 8.0, 1.0, -6.0, -3.0, 4.0],
	"soldier": [10.0, 5.0, 4.0, -8.0, -3.0, 5.0],
	"coward": [5.0, 6.0, -3.0, -12.0, -4.0, 8.0],
}
const SCANNED_FILES: Array[String] = [
	"res://core/ai/combat_ai.gd",
	"res://core/ai/combat_telemetry.gd",
	"res://core/combat/enemy_ai.gd",
	"res://core/ai/ai_decision_runner.gd",
	"res://core/ai/combat_orders.gd",
	"res://core/combat/combat_system.gd",
	"res://scenes/combat/combat_production_scene.gd",
]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
	print("=== IA-2b TEST ===")
	_test_a_discard()
	_test_b_preferred()
	_test_c_real_profiles()
	_test_d_console()
	_test_e_telemetry()
	_test_f_contracts()
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	_clean_tmp()
	print("=== IA-2b: %d OK, %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _cand(action: String, targets: Array, tags: Array, costs: Dictionary = {}, damage: float = 0.0, effect: float = 0.0) -> Dictionary:
	var ids: Array[String] = []
	ids.assign(targets)
	var typed_tags: Array[StringName] = []
	typed_tags.assign(tags)
	return {
		"action_id": action, "actor_id": "ia2b_actor", "target_ids": ids, "tags": typed_tags,
		"costs": costs, "success_chance": 0.5, "expected_damage": damage,
		"kill_possible": false, "effect_estimate": effect,
	}


func _wolf_candidates(recover_effect: float = 0.0) -> Array:
	var attack: Array = [CombatTags.TAG_ATTACK]
	var costly: Array = [CombatTags.TAG_ATTACK, CombatTags.TAG_COSTLY]
	return [
		_cand(BASIC, ["companion_mira"], attack, {}, 0.5),
		_cand(BASIC, ["player"], attack, {}, 0.5),
		_cand(HEAVY, ["companion_mira"], costly, {"stamina": 15.0}, 0.619),
		_cand(HEAVY, ["player"], costly, {"stamina": 15.0}, 0.619),
		_cand(RECOVER, [], [CombatTags.TAG_RECOVER], {}, 0.0, recover_effect),
	]


func _snap(candidates: Array, hp_ratio: float = 1.0) -> Dictionary:
	var opponents: Array = []
	for id in ["companion_mira", "player"]:
		opponents.append({"id": id, "hp_state": CombatTags.HP_HEALTHY, "threat": CombatTags.THREAT_HIGH, "conditions": [], "targetable": true})
	var snapshot: Dictionary = {
		"actor_id": "ia2b_actor",
		"self": {"id": "ia2b_actor", "hp_ratio": hp_ratio, "hp_state": CombatTags.HP_HEALTHY, "resources": {"health": 50.0, "stamina": 35.0}, "conditions": [], "last_attacker_id": ""},
		"allies": [],
		"opponents": opponents,
		"candidates": candidates,
	}
	CombatSnapshot.deep_freeze(snapshot)
	return snapshot


func _ctx(seed_value: int = 7) -> CombatAIContext:
	var c := CombatAIContext.new()
	c.set_seed(seed_value)
	return c


func _beast() -> BehaviorProfile:
	return BehaviorProfileRegistry.get_profile(&"beast")


func _ids(entries: Array) -> Array[String]:
	var out: Array[String] = []
	for entry in entries:
		out.append(String(entry["action_id"]))
	return out


# ================================================================ A — sin efecto

func _test_a_discard() -> void:
	print("-- A: candidatas sin efecto")
	var snapshot: Dictionary = _snap(_wolf_candidates(0.0))
	var before: String = str(snapshot)
	var d: Dictionary = CombatAI.decide(snapshot, _beast(), _ctx())
	_check(not _ids(d["candidates"]).has(RECOVER) and d["candidates"].size() == 4, "recuperar sin efecto no se puntúa")
	_check(d["discarded"].size() == 1 and d["discarded"][0]["action_id"] == RECOVER and d["discarded"][0]["reason"] == "no_effect", "queda anotado en discarded")
	_check(str(snapshot) == before and CombatSnapshot.is_deep_frozen(snapshot), "el snapshot no se muta")
	var useful: Dictionary = CombatAI.decide(_snap(_wolf_candidates(2.5)), _beast(), _ctx())
	_check(_ids(useful["candidates"]).has(RECOVER) and useful["discarded"].is_empty(), "recuperar con efecto parcial sí compite")
	var mixed: Dictionary = CombatAI.decide(_snap([
		_cand(DEFEND, [], [CombatTags.TAG_DEFENSE]),
		_cand(FLEE, [], [CombatTags.TAG_FLEE]),
		_cand(BASIC, ["player"], [CombatTags.TAG_ATTACK]),
	]), _beast(), _ctx())
	_check(_ids(mixed["discarded"]) == _ids([{"action_id": DEFEND}, {"action_id": FLEE}]) and mixed["discarded"][0]["reason"] == "no_effect", "defender sin efecto se descarta")
	_check(not _ids(mixed["candidates"]).has(FLEE) and mixed["discarded"][1]["reason"] == "flee_not_broken" and _ids(mixed["candidates"]).has(BASIC), "IA-4a: huir no se puntúa sin moral rota; un ataque sin daño no se descarta")
	var nothing: Dictionary = CombatAI.decide(_snap([_cand(RECOVER, [], [CombatTags.TAG_RECOVER])]), _beast(), _ctx())
	_check((nothing["chosen"] as Dictionary).is_empty() and nothing["discarded"].size() == 1, "solo acciones inútiles: chosen vacío")


# ================================================================ B — preferido

func _test_b_preferred() -> void:
	print("-- B: preferido conservado en reintentos")
	var snapshot: Dictionary = _snap(_wolf_candidates())
	var first: Dictionary = CombatAI.decide(snapshot, _beast(), _ctx(11))
	_check(",".join(first["valid_targets"]) == "companion_mira,player" and not first["preferred_kept"], "primera decisión: preferido sorteado entre los válidos")

	var strict: BehaviorProfile = _beast()
	strict.decision_flexibility = 0.0
	var kept_all: bool = true
	var no_rng: bool = true
	for previous in ["companion_mira", "player"]:
		var ctx: CombatAIContext = _ctx(23)
		var state: String = ctx.rng_state_string()
		var d: Dictionary = CombatAI.decide(snapshot, strict, ctx, previous)
		kept_all = kept_all and d["preferred_id"] == previous and d["preferred_kept"]
		no_rng = no_rng and ctx.rng_state_string() == state
	_check(kept_all, "el preferido anterior se conserva si sigue siendo válido")
	_check(no_rng, "conservarlo no consume el RNG de IA")
	var gone: Dictionary = CombatAI.decide(snapshot, _beast(), _ctx(11), "ia2b_fled")
	_check(not gone["preferred_kept"] and gone["preferred_id"] == first["preferred_id"], "si deja de ser válido se vuelve a calcular")


# ================================================================ C — perfiles reales

func _test_c_real_profiles() -> void:
	print("-- C: pesos de los perfiles (.tres)")
	for profile_id in EXPECTED_WEIGHTS.keys():
		var profile: BehaviorProfile = BehaviorProfileRegistry.get_profile(StringName(profile_id))
		var ok: bool = String(profile.id) == profile_id and profile.weights.size() == 6
		for i in CombatAI.CONSIDERATIONS.size():
			var key: String = String(CombatAI.CONSIDERATIONS[i])
			ok = ok and is_equal_approx(float(profile.weights.get(key, INF)), float(EXPECTED_WEIGHTS[profile_id][i]))
		_check(ok, "%s: pesos de §4.2" % profile_id)
	_check(is_equal_approx(_beast().decision_flexibility, 5.0), "beast: flexibilidad 5")
	_check(_beast().target_bonus < _beast().decision_flexibility, "beast: la flexibilidad sigue superando al bonus")

	var d: Dictionary = CombatAI.decide(_snap(_wolf_candidates()), _beast(), _ctx(), "player")
	var shares: Array[float] = []
	for eligible in d["eligibles"]:
		shares.append(100.0 * float(eligible["probability"]))
	shares.sort()
	var expected: Array[float] = [11.1, 13.0, 37.0, 38.9]
	var close: bool = shares.size() == 4
	for i in mini(shares.size(), 4):
		close = close and absf(shares[i] - expected[i]) < 0.2
	_check(close, "lobo sano: reparto 38,9 / 37,0 / 13,0 / 11,1 %% (salió %s)" % str(shares))


# ================================================================ D — consola

func _test_d_console() -> void:
	print("-- D: bloque de consola")
	var d: Dictionary = CombatAI.decide(_snap(_wolf_candidates()), _beast(), _ctx(3), "player")
	var text: String = CombatAI.format_decision(d, "[R1][ia2b_actor] decisión #0.1")
	print(text)
	_check(text.begins_with("[R1][ia2b_actor] decisión #0.1 perfil=beast"), "cabecera con ronda, actor, decisión y perfil")
	_check(text.contains("Candidatas:") and text.contains("elegibles:") and text.contains("Desglose "), "candidatas, elegibles y desglose")
	_check(text.contains("Descartada (sin efecto): recover"), "la descartada sale en consola")
	var exact: bool = true
	for entry in d["candidates"]:
		var total: float = float(entry["target_bonus"]) + float(entry["order_bonus"]) + float(entry["survival_bonus"])
		for id in CombatAI.CONSIDERATIONS:
			total += float(entry["terms"][String(id)]["contribution"])
		exact = exact and is_equal_approx(total, float(entry["score"]))
	_check(exact, "el desglose suma el total en todas las candidatas")
	var empty: String = CombatAI.format_decision(CombatAI.decide(_snap([]), _beast(), _ctx()), "[R1][x]")
	_check(empty.contains("Sin acción elegible"), "sin candidatas no rompe")
	_check(CombatAI.verbose, "CombatAI.verbose activado por defecto")


# ================================================================ E — telemetría

func _clean_tmp() -> void:
	var dir: DirAccess = DirAccess.open(ProjectSettings.globalize_path(TMP_DIR))
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


func _test_e_telemetry() -> void:
	print("-- E: evento decision en el .jsonl")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_DIR))
	_clean_tmp()
	CombatTelemetry.enabled = true
	CombatTelemetry.log_dir = TMP_DIR
	var telemetry := CombatTelemetry.new()
	telemetry.begin({"marker": "ia2b"})
	var recorder := CombatTelemetryRecorder.new()
	recorder.setup(telemetry)
	var event: Dictionary = CombatAI.decide(_snap(_wolf_candidates()), _beast(), _ctx(5))
	event.merge({"decision_seq": 4, "kind": "evaluator", "attempt": 1}, true)
	EventBus.emit_signal("ai_decision_made", event)
	recorder.detach()
	telemetry.end({"outcome": "test"})

	var logged: Dictionary = {}
	for line in FileAccess.get_file_as_string(telemetry.current_path()).split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary and parsed.get("event", "") == "decision":
			logged = parsed
	_check(not logged.is_empty() and int(logged.get("decision_seq", -1)) == 4 and logged.get("kind", "") == "evaluator", "decision con decision_seq y kind")
	var missing: Array[String] = []
	for key in ["actor_id", "profile_id", "morale_state", "rng_state_before", "rng_state_after", "snapshot_summary", "candidates", "discarded", "valid_targets", "flexibility", "eligibles", "roll", "chosen"]:
		if not logged.has(key):
			missing.append(key)
	_check(missing.is_empty(), "claves de §11.3 (faltan: %s)" % str(missing))
	var terms_ok: bool = not (logged.get("candidates", []) as Array).is_empty()
	for entry in logged.get("candidates", []):
		for id in CombatAI.CONSIDERATIONS:
			var term: Dictionary = (entry.get("terms", {}) as Dictionary).get(String(id), {})
			terms_ok = terms_ok and term.has_all(["raw", "ref", "normalized", "weight", "contribution"])
		terms_ok = terms_ok and entry.has_all(["target_bonus", "order_bonus", "survival_bonus", "score"])
	_check(terms_ok, "cada candidata con raw, ref, normalized, weight, contribution, bonus y score")


# ================================================================ F — contratos

func _test_f_contracts() -> void:
	print("-- F: contratos")
	_check(CombatTelemetry.AI_VERSION == "0.5.1", "AI_VERSION es 0.5.0")
	var enemy: String = FileAccess.get_file_as_string("res://core/combat/enemy_ai.gd")
	var runner: String = FileAccess.get_file_as_string("res://core/ai/ai_decision_runner.gd")
	_check(runner.contains("CombatAI.decide(") and enemy.contains("_runner.decide_and_act()") and not enemy.contains("TargetPicker.pick(") and not enemy.contains("attack_skill_id"), "EnemyAI decide con CombatAI (vía AIDecisionRunner), sin skill fija")
	var scene: String = FileAccess.get_file_as_string("res://scenes/combat/combat_production_scene.gd")
	_check(not scene.contains("\"attack_skill_id\", \"skill.enemy"), "la escena ya no asigna la skill del enemigo")
	var combat: String = FileAccess.get_file_as_string("res://core/combat/combat_system.gd")
	_check(combat.contains("\"buffs_applied\": buffs_applied,"), "las skills SELF devuelven buffs_applied")
	var temporal: Array[String] = []
	for path in SCANNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty() or text.contains("TEMPORAL IA-2"):
			temporal.append(path.get_file())
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-2 %s" % str(temporal))
