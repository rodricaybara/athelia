extends Node
## Test IA-3a: CombatOrders, bonificación por orden en CombatAI, cambio de orden en la escena de
## combate, migración desde Party, telemetría y contratos.
## Ejecutar: abrir test/ia3a_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## Salida esperada que NO es un fallo: EXACTAMENTE 2 advertencias en Depurador → Errores
## («[CombatOrders] Orden desconocida» para 'protect_ally' y para 'ia3a_unknown'), provocadas a
## propósito. En Output, líneas «IA-3a orden rechazada/cambiada» y «orden sin cambios».
##
## Fuera de alcance (se valida en partida real): CompanionAI contra GameLoop/Combat.

const TMP_DIR: String = "user://logs/ia3a_test_tmp"
const SCENE_SCRIPT: String = "res://scenes/combat/combat_production_scene.gd"
const MIRA: String = "companion_mira"
const LIGHT: String = "skill.attack.light"
const HEAVY: String = "skill.attack.heavy"
const DEFEND: String = "skill.companion.defend"
const RECOVER: String = "skill.companion.recover"
const SCANNED_FILES: Array[String] = [
	"res://core/ai/combat_orders.gd",
	"res://core/ai/ai_decision_runner.gd",
	"res://core/ai/combat_ai.gd",
	"res://core/ai/combat_ai_context.gd",
	"res://core/companions/companion_ai.gd",
	"res://core/combat/enemy_ai.gd",
	"res://scenes/combat/combat_production_scene.gd",
]

var _passed: int = 0
var _failed: int = 0
var _changes: Array = []


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
	print("=== IA-3a TEST ===")
	CombatOrders.reset_warnings()
	_test_a_resolve()
	_test_b_bonus()
	_test_c_survival()
	_test_d_determinism()
	_test_e_change()
	_test_f_migration()
	_test_g_telemetry()
	_test_h_contracts()
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	print("=== IA-3a: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ datos de prueba

func _cand(action: String, targets: Array, tags: Array, costs: Dictionary = {}, damage: float = 0.0, effect: float = 0.0) -> Dictionary:
	var ids: Array[String] = []
	ids.assign(targets)
	var typed_tags: Array[StringName] = []
	typed_tags.assign(tags)
	var total: float = 0.0
	for key in costs:
		total += float(costs[key])
	return {
		"action_id": action, "actor_id": MIRA, "target_ids": ids, "tags": typed_tags,
		"costs": costs, "resource_cost": total, "success_chance": 0.75,
		"expected_damage": damage, "kill_possible": false, "effect_estimate": effect,
	}


## e1 gravemente herido y poco peligroso; e2 sano y peligroso; e3 sano y poco peligroso.
func _opponents() -> Array:
	return [
		{"id": "e1", "hp_state": CombatTags.HP_BADLY_HURT, "threat": CombatTags.THREAT_LOW, "conditions": [], "targetable": true},
		{"id": "e2", "hp_state": CombatTags.HP_HEALTHY, "threat": CombatTags.THREAT_HIGH, "conditions": [], "targetable": true},
		{"id": "e3", "hp_state": CombatTags.HP_HEALTHY, "threat": CombatTags.THREAT_LOW, "conditions": [], "targetable": true},
	]


func _candidates() -> Array:
	var attack: Array = [CombatTags.TAG_ATTACK]
	var heavy: Array = [CombatTags.TAG_ATTACK, CombatTags.TAG_COSTLY]
	var result: Array = []
	for target in ["e1", "e2", "e3"]:
		result.append(_cand(HEAVY, [target], heavy, {"stamina": 25.0}, 5.0))
		result.append(_cand(LIGHT, [target], attack, {"stamina": 10.0}, 3.0))
	result.append(_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], {"stamina": 10.0}, 0.0, 5.0))
	result.append(_cand(RECOVER, [], [CombatTags.TAG_RECOVER], {}, 0.0, 5.0))
	return result


func _snap(attacker_of_player: String = "e2", hp_ratio: float = 1.0, candidates: Array = [], opponents: Array = []) -> Dictionary:
	return {
		"schema_version": 1,
		"actor_id": MIRA,
		"side": CombatTags.SIDE_ALLY,
		"self": {"id": MIRA, "hp_ratio": hp_ratio, "hp_state": CombatTags.HP_HEALTHY, "resources": {"health": 75.0, "stamina": 50.0}, "conditions": [], "last_attacker_id": ""},
		"player": {"id": "player", "hp_state": CombatTags.HP_HEALTHY, "conditions": [], "last_attacker_id": attacker_of_player},
		"allies": [],
		"opponents": _opponents() if opponents.is_empty() else opponents,
		"candidates": _candidates() if candidates.is_empty() else candidates,
	}


func _profile(obedience: float = 1.0) -> BehaviorProfile:
	var profile: BehaviorProfile = BehaviorProfileRegistry.get_profile(&"companion")
	profile.obedience = obedience
	return profile


func _ctx(seed_value: int = 7) -> CombatAIContext:
	var context := CombatAIContext.new()
	context.set_seed(seed_value)
	return context


func _decide(order: StringName, snapshot: Dictionary = {}, profile: BehaviorProfile = null, seed_value: int = 7) -> Dictionary:
	var snap: Dictionary = _snap() if snapshot.is_empty() else snapshot
	var used: BehaviorProfile = _profile() if profile == null else profile
	return CombatAI.decide(snap, used, _ctx(seed_value), "", order)


func _key(entry: Dictionary) -> String:
	var targets: Array = entry["target_ids"]
	var text: String = String(entry["action_id"])
	if not targets.is_empty():
		text += ">" + String(targets[0])
	return text


func _keys(decision: Dictionary) -> Array:
	return decision["candidates"].map(func(entry: Dictionary) -> String: return _key(entry))


## Candidatas que reciben order_bonus, ordenadas.
func _boosted(decision: Dictionary) -> Array:
	var result: Array = []
	for entry in decision["candidates"]:
		if not is_zero_approx(float(entry["order_bonus"])):
			result.append(_key(entry))
	result.sort()
	return result


func _on_targets(targets: Array) -> Array:
	var result: Array = []
	for target in targets:
		result.append("%s>%s" % [HEAVY, target])
		result.append("%s>%s" % [LIGHT, target])
	result.sort()
	return result


# ================================================================ A — órdenes

func _test_a_resolve() -> void:
	print("-- A: órdenes")
	var free: Dictionary = _decide(CombatOrders.FREE)
	_check(_boosted(free).is_empty() and not free["order_applicable"] and free["order_id"] == "free", "free no aporta")

	var protect: Dictionary = _decide(CombatOrders.PROTECT)
	_check(protect["order_applicable"] and _boosted(protect) == _on_targets(["e2"]), "protect: solo contra el atacante del protagonista")
	var no_attacker: Dictionary = _decide(CombatOrders.PROTECT, _snap(""))
	_check(not no_attacker["order_applicable"] and no_attacker["order_reason"] == "no_attacker" and _boosted(no_attacker).is_empty(), "protect sin atacante: no aplicable con motivo")
	var gone: Dictionary = _decide(CombatOrders.PROTECT, _snap("e9"))
	_check(not gone["order_applicable"] and gone["order_reason"] == "attacker_not_valid", "protect con atacante fuera del combate: no aplicable")
	var down: Array = _opponents()
	down[1]["conditions"] = [CombatTags.CONDITION_INCAPACITATED]
	_check(not _decide(CombatOrders.PROTECT, _snap("e2", 1.0, [], down))["order_applicable"], "protect con atacante incapacitado: no aplicable")

	_check(_boosted(_decide(CombatOrders.ATTACK_WEAKEST)) == _on_targets(["e1"]), "attack_weakest: el más herido")
	_check(_boosted(_decide(CombatOrders.ATTACK_DANGEROUS)) == _on_targets(["e2"]), "attack_dangerous: el de más amenaza")
	var tied: Array = _opponents()
	tied[0]["hp_state"] = CombatTags.HP_HEALTHY
	_check(_boosted(_decide(CombatOrders.ATTACK_WEAKEST, _snap("e2", 1.0, [], tied))) == _on_targets(["e1", "e2", "e3"]), "empate: bonifica a todos")
	var only_self: Array = [_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], {}, 0.0, 5.0)]
	var no_targets: Dictionary = _decide(CombatOrders.ATTACK_WEAKEST, _snap("e2", 1.0, only_self))
	_check(not no_targets["order_applicable"] and no_targets["order_reason"] == "no_targets", "sin objetivos ofensivos: no aplicable")

	var defensive: Dictionary = _decide(CombatOrders.DEFENSIVE)
	_check(_boosted(defensive) == [DEFEND, RECOVER], "defensive: defender y recuperar")
	var useless: Array = _candidates()
	for candidate in useless:
		if (candidate["tags"] as Array).has(CombatTags.TAG_RECOVER) or (candidate["tags"] as Array).has(CombatTags.TAG_DEFENSE):
			candidate["effect_estimate"] = 0.0
	var no_effect: Dictionary = _decide(CombatOrders.DEFENSIVE, _snap("e2", 1.0, useless))
	_check(not no_effect["order_applicable"] and no_effect["order_reason"] == "no_matching_candidates", "defensive sin acciones con efecto: no aplicable tras el descarte")

	var conserve: Dictionary = _decide(CombatOrders.CONSERVE)
	var heavy_keys: Array = ["%s>e1" % HEAVY, "%s>e2" % HEAVY, "%s>e3" % HEAVY]
	_check(_boosted(conserve) == heavy_keys, "conserve: solo las costly")
	_check(conserve["order_value"] < 0.0, "conserve penaliza")

	var same: bool = true
	for order in CombatOrders.ORDER_IDS:
		same = same and _keys(_decide(order)) == _keys(free)
	_check(same, "ninguna orden añade ni quita candidatas")
	_check(_boosted(_decide(&"")).is_empty() and _decide(&"")["order_id"] == "" and _decide(&"")["order_reason"] == "no_order", "sin orden (enemigos): nada")
	_check(CombatOrders.normalize(&"protect_ally") == CombatOrders.FREE and CombatOrders.normalize(&"protect_ally") == CombatOrders.FREE, "protect_ally reservada → free (un aviso)")
	_check(not CombatOrders.is_valid(&"protect_ally") and CombatOrders.get_warnings().size() == 1, "el aviso sale una sola vez")


# ================================================================ B — bonificación

func _test_b_bonus() -> void:
	print("-- B: magnitud, obediencia y desglose")
	var expected: Dictionary = {"protect": 8.0, "attack_weakest": 6.0, "attack_dangerous": 6.0, "defensive": 6.0, "conserve": -5.0}
	var loaded: Dictionary = {}
	for key in expected:
		loaded[key] = CombatOrders.get_scale(StringName(key))
	print("[IA-3a] Magnitudes cargadas: ", loaded)
	_check(loaded == expected and CombatOrders.get_scale(CombatOrders.FREE) == 0.0, "magnitudes de ai_scales.json")
	_check(AIScales.validate().is_empty(), "AIScales.validate() sin errores")
	print("[IA-3a] Perfil cargado: ", _profile().summary())
	_check(_profile().id == &"companion" and _profile().obedience == 1.0 and _profile().target_preference == &"none" and _profile().weights.size() == 6, "perfil companion")

	_check(is_equal_approx(_decide(CombatOrders.PROTECT)["order_value"], 8.0), "obediencia 1: bonificación completa")
	_check(is_equal_approx(_decide(CombatOrders.PROTECT, {}, _profile(0.5))["order_value"], 4.0), "obediencia 0,5: la mitad")
	var ignored: Dictionary = _decide(CombatOrders.PROTECT, {}, _profile(0.0))
	_check(_boosted(ignored).is_empty() and is_zero_approx(ignored["order_value"]), "obediencia 0: nada")

	var sums: bool = true
	for entry in _decide(CombatOrders.PROTECT)["candidates"]:
		var total: float = float(entry["target_bonus"]) + float(entry["order_bonus"]) + float(entry["survival_bonus"])
		for id in CombatAI.CONSIDERATIONS:
			total += float(entry["terms"][String(id)]["contribution"])
		sums = sums and is_equal_approx(total, float(entry["score"]))
	_check(sums, "el desglose suma el total")
	var text: String = CombatAI.format_decision(_decide(CombatOrders.PROTECT), "[test]")
	_check(text.contains("orden=protect (+8.0)"), "la consola muestra la orden")
	_check(CombatAI.format_decision(_decide(CombatOrders.PROTECT, _snap("")), "[test]").contains("sin efecto: no_attacker"), "la consola muestra por qué no aplica")


# ================================================================ C — supervivencia

func _test_c_survival() -> void:
	print("-- C: supervivencia con orden agresiva")
	var decision: Dictionary = _decide(CombatOrders.ATTACK_WEAKEST, _snap("e2", 0.1))
	var survival: float = 0.0
	for entry in decision["candidates"]:
		if String(entry["action_id"]) == DEFEND:
			survival = float(entry["survival_bonus"])
	_check(is_equal_approx(survival, _profile().survival_bonus), "defender recibe survival_bonus")
	var eligible: bool = false
	for entry in decision["eligibles"]:
		eligible = eligible or String(entry["action_id"]) == DEFEND
	_check(eligible, "defender sigue siendo elegible con attack_weakest")


# ================================================================ D — determinismo

func _test_d_determinism() -> void:
	print("-- D: determinismo")
	var same: bool = true
	for order in CombatOrders.ORDER_IDS:
		var first: Dictionary = _decide(order, {}, null, 99)
		var second: Dictionary = _decide(order, {}, null, 99)
		same = same and first["chosen"] == second["chosen"] and first["rng_state_after"] == second["rng_state_after"]
	_check(same, "mismo snapshot, perfil, orden y semilla: misma decisión")
	var frozen: Dictionary = _snap()
	CombatSnapshot.deep_freeze(frozen)
	_check(_decide(CombatOrders.PROTECT, frozen)["order_applicable"], "funciona con el snapshot congelado")


# ================================================================ E — cambio de orden

func _on_changed(companion_id: String, order_id: StringName) -> void:
	_changes.append([companion_id, order_id])


func _make_scene(context: CombatAIContext, in_phase: Array) -> Node:
	var scene: Node = (load(SCENE_SCRIPT) as GDScript).new()
	scene.set("_ai_context", context)
	var ids: Array[String] = [MIRA]
	scene.set("companion_ids", ids)
	scene.set("order_phase_check", func() -> bool: return in_phase[0])
	return scene


func _test_e_change() -> void:
	print("-- E: cambio de orden en la escena de combate")
	var context: CombatAIContext = _ctx()
	context.register(MIRA, &"companion")
	context.register("e1", &"beast")
	var in_phase: Array = [false]
	var scene: Node = _make_scene(context, in_phase)
	EventBus.mira_order_changed.connect(_on_changed)
	var state: CombatAIState = context.get_state(MIRA)

	scene.call("_on_mira_order_requested", MIRA, CombatOrders.PROTECT)
	_check(state.active_order == &"" and _changes.is_empty(), "fuera de la selección del jugador: rechazada")
	in_phase[0] = true
	scene.call("_on_mira_order_requested", "e1", CombatOrders.PROTECT)
	_check(context.get_state("e1").active_order == &"" and _changes.is_empty(), "quien no es companion: rechazada")
	scene.call("_on_mira_order_requested", MIRA, CombatOrders.PROTECT)
	_check(state.active_order == CombatOrders.PROTECT and _changes == [[MIRA, CombatOrders.PROTECT]], "petición válida: cambia y avisa")
	scene.call("_on_mira_order_requested", MIRA, CombatOrders.PROTECT)
	_check(_changes.size() == 1, "misma orden: sin señal")
	scene.call("_on_mira_order_requested", MIRA, &"ia3a_unknown")
	_check(state.active_order == CombatOrders.FREE and _changes.size() == 2, "orden desconocida: free")
	_check(not context.set_order("nadie", CombatOrders.PROTECT), "set_order sin estado devuelve false")

	EventBus.mira_order_changed.disconnect(_on_changed)
	scene.free()


# ================================================================ F — migración

func _test_f_migration() -> void:
	print("-- F: migración desde CompanionStrategy")
	_check(CombatOrders.from_legacy_strategy(Party.CompanionStrategy.AGGRESSIVE) == CombatOrders.ATTACK_WEAKEST, "AGGRESSIVE → attack_weakest")
	_check(CombatOrders.from_legacy_strategy(Party.CompanionStrategy.DEFENSIVE) == CombatOrders.ATTACK_DANGEROUS, "DEFENSIVE → attack_dangerous")
	_check(CombatOrders.from_legacy_strategy(Party.CompanionStrategy.AREA_FOCUS) == CombatOrders.FREE, "AREA_FOCUS → free")
	_check(CombatOrders.from_legacy_strategy(Party.CompanionStrategy.BERSERKER) == CombatOrders.FREE, "BERSERKER → free")
	var mira: CharacterDefinition = load("res://data/characters/companions/companion_mira.tres") as CharacterDefinition
	print("[IA-3a] Mira cargada: perfil=%s skills=%s" % [mira.behavior_profile_id, str(mira.skills)])
	_check(mira.behavior_profile_id == &"companion" and mira.skills.has(HEAVY), "Mira: perfil companion y ataque pesado")
	var base: CharacterDefinition = load("res://data/characters/companions/companion_base.tres") as CharacterDefinition
	_check(base.behavior_profile_id == &"companion", "companion_base: perfil companion")


# ================================================================ G — telemetría

func _test_g_telemetry() -> void:
	print("-- G: telemetría")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_DIR))
	_clean_tmp()
	CombatTelemetry.enabled = true
	CombatTelemetry.log_dir = TMP_DIR

	var context: CombatAIContext = _ctx()
	_check(CombatTelemetryHeader.active_order_of(context) == null, "sin orden: mira_order null")
	context.register(MIRA, &"companion")
	context.set_order(MIRA, CombatOrders.PROTECT)
	var header: Dictionary = CombatTelemetryHeader.build_start_payload(context, {"ally": [], "enemy": []})
	_check(header["mira_order"] == "protect", "combat_start.mira_order")

	var telemetry := CombatTelemetry.new()
	telemetry.begin(header)
	var recorder := CombatTelemetryRecorder.new()
	recorder.setup(telemetry)
	var event: Dictionary = _decide(CombatOrders.PROTECT)
	event.merge({"decision_seq": 1, "kind": "evaluator", "attempt": 1}, true)
	EventBus.emit_signal("ai_decision_made", event)
	var in_phase: Array = [true]
	var scene: Node = _make_scene(context, in_phase)
	scene.set("_telemetry", telemetry)
	scene.call("_on_mira_order_requested", MIRA, CombatOrders.DEFENSIVE)
	scene.call("_on_mira_order_requested", MIRA, &"ia3a_unknown")
	scene.set("_telemetry", null)
	scene.free()
	recorder.detach()
	telemetry.end({"outcome": "test"})

	var records: Array = []
	for line in FileAccess.get_file_as_string(telemetry.current_path()).split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			records.append(parsed)
	var decision: Dictionary = {}
	var changed: Dictionary = {}
	var unknown: bool = false
	var ordered: bool = not records.is_empty()
	for i in records.size():
		var record: Dictionary = records[i]
		ordered = ordered and int(record.get("event_seq", -1)) == i
		if record["event"] == "decision":
			decision = record
		elif record["event"] == "order_changed" and changed.is_empty():
			changed = record
		elif record["event"] == "error" and record.get("code", "") == "unknown_order":
			unknown = true
	_check(decision.get("order_id", "") == "protect" and decision.has("order_applicable") and decision.has("order_reason"), "decision con order_id, order_applicable y order_reason")
	_check(not (decision.get("candidates", []) as Array).is_empty() and decision["candidates"][0].has("order_bonus"), "order_bonus por candidata")
	_check(changed.get("companion_id", "") == MIRA and changed.get("previous_order_id", "") == "protect" and changed.get("order_id", "") == "defensive", "evento order_changed")
	_check(unknown, "error unknown_order")
	_check(ordered, "event_seq sin huecos")
	_clean_tmp()


func _clean_tmp() -> void:
	var dir: DirAccess = DirAccess.open(TMP_DIR)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


# ================================================================ H — contratos

func _test_h_contracts() -> void:
	print("-- H: contratos")
	_check(CombatTelemetry.AI_VERSION == "0.4.0", "AI_VERSION es 0.4.0")
	var companion: String = FileAccess.get_file_as_string("res://core/companions/companion_ai.gd")
	_check(companion.contains("_runner.decide_and_act()") and not companion.contains("legacy_selector") and not companion.contains("get_strategy") and not companion.contains("attack_skill_id"), "CompanionAI usa el evaluador, sin selectores heredados")
	var orders: String = FileAccess.get_file_as_string("res://core/ai/combat_orders.gd")
	var impure: RegEx = RegEx.create_from_string("\\bCombat\\.|\\brand(f|i|f_range|i_range|omize)\\(|\\.rng\\b|pick_one")
	var code: String = ""
	for line in orders.split("\n"):
		code += line.split("#")[0] + "\n"
	_check(impure.search(code) == null, "CombatOrders es puro (sin Combat ni RNG)")
	var private_access: RegEx = RegEx.create_from_string("[A-Za-z0-9_\\)\\]]\\._[A-Za-z]")
	var offenders: Array[String] = []
	var temporal: Array[String] = []
	for path in SCANNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty():
			offenders.append("%s no legible" % path)
			continue
		for line in text.split("\n"):
			if private_access.search(line.split("#")[0]) != null:
				offenders.append("%s: %s" % [path.get_file(), line.strip_edges()])
		if text.contains("TEMPORAL IA-3"):
			temporal.append(path.get_file())
	if not offenders.is_empty():
		print("        ", offenders)
	_check(offenders.is_empty(), "sin acceso a miembros privados")
	_check(temporal.is_empty(), "sin marcas TEMPORAL IA-3 %s" % str(temporal))
