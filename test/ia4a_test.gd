extends Node
## Test IA-4a: MoraleModel, estados e histéresis, modificadores de SHAKEN, huida por moral,
## MoraleTracker, evaluación en el turno enemigo, retirada de la moral de grupo, telemetría y
## contratos.
## Ejecutar: abrir test/ia4a_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
## No provoca advertencias a propósito.

const TMP_DIR: String = "user://logs/ia4a_test_tmp"
const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "companion_mira"
const BASIC: String = "skill.enemy.basic_attack"
const DEFEND: String = "skill.enemy.defend"
const FLEE: String = "skill.enemy.flee"
const E1: String = "ia4a_e1"
const E2: String = "ia4a_e2"
const E3: String = "ia4a_e3"
const WOLF: String = "ia4a_wolf"
const SCANNED_FILES: Array[String] = [
	"res://core/ai/morale_model.gd",
	"res://core/ai/morale_tracker.gd",
	"res://core/ai/combat_ai.gd",
	"res://core/ai/combat_ai_state.gd",
	"res://core/ai/ai_decision_runner.gd",
	"res://core/ai/combat_telemetry_recorder.gd",
	"res://core/combat/enemy_ai.gd",
	"res://scenes/combat/combat_production_scene.gd",
]

var _passed: int = 0
var _failed: int = 0
var _transitions: Array = []


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
	var saved_order: Array[String] = GameLoop.turn_order.duplicate()
	var saved_participants: Array[String] = GameLoop.participants.duplicate()
	print("=== IA-4a TEST ===")
	_test_a_model()
	_test_b_states()
	_test_c_evaluator()
	_test_d_flee()
	_test_e_tracker_and_turn()
	_test_f_group_morale_removed()
	_test_g_telemetry()
	_test_h_contracts()
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	GameLoop.turn_order = saved_order
	GameLoop.participants = saved_participants
	print("=== IA-4a: %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ datos de prueba

## Datos construidos (el ejemplo de la spec §9): la prueba no depende del ajuste de los perfiles.
func _config() -> Dictionary:
	return {
		"base": 100,
		"events": {"ally_died": 15, "leader_died": 35, "big_hit_taken": 10},
		"big_hit_pct": 25,
		"health_tiers": [{"below": 0.5, "penalty": 20}, {"below": 0.25, "penalty": 30}],
		"conditions": {"outnumbered": 15},
		"thresholds": {"shaken_enter": 70, "shaken_exit": 75, "broken": 35},
	}


func _eval(events: Array = [], hp_ratio: float = 1.0, conditions: Array = [], previous: StringName = &"STEADY") -> Dictionary:
	return MoraleModel.evaluate(_config(), {"events": events, "hp_ratio": hp_ratio, "conditions": conditions}, previous)


func _cand(action: String, targets: Array, tags: Array, damage: float = 0.0, effect: float = 0.0) -> Dictionary:
	var ids: Array[String] = []
	ids.assign(targets)
	var typed_tags: Array[StringName] = []
	typed_tags.assign(tags)
	return {
		"action_id": action, "actor_id": E1, "target_ids": ids, "tags": typed_tags,
		"costs": {}, "resource_cost": 0.0, "success_chance": 0.75,
		"expected_damage": damage, "kill_possible": false, "effect_estimate": effect,
	}


func _candidates(with_flee: bool = true) -> Array:
	var result: Array = [
		_cand(BASIC, [PLAYER], [CombatTags.TAG_ATTACK], 6.0),
		_cand(DEFEND, [], [CombatTags.TAG_DEFENSE], 0.0, 5.0),
	]
	if with_flee:
		result.append(_cand(FLEE, [], [CombatTags.TAG_FLEE]))
	return result


func _snap(candidates: Array, hp_ratio: float = 0.2) -> Dictionary:
	return {
		"schema_version": 1,
		"actor_id": E1,
		"side": CombatTags.SIDE_ENEMY,
		"self": {"id": E1, "hp_ratio": hp_ratio, "hp_state": CombatTags.HP_BADLY_HURT, "resources": {"health": 12.0, "stamina": 40.0}, "conditions": [], "last_attacker_id": ""},
		"player": {"id": PLAYER, "hp_state": CombatTags.HP_HEALTHY, "conditions": [], "last_attacker_id": ""},
		"allies": [],
		"opponents": [{"id": PLAYER, "hp_state": CombatTags.HP_HEALTHY, "threat": CombatTags.THREAT_HIGH, "conditions": [], "targetable": true}],
		"candidates": candidates,
	}


func _bandit() -> BehaviorProfile:
	return BehaviorProfileRegistry.get_profile(&"bandit")


func _ctx(seed_value: int = 11) -> CombatAIContext:
	var context := CombatAIContext.new()
	context.set_seed(seed_value)
	return context


func _decide(morale: StringName, profile: BehaviorProfile = null, candidates: Array = [], context: CombatAIContext = null) -> Dictionary:
	var used: BehaviorProfile = _bandit() if profile == null else profile
	var list: Array = _candidates() if candidates.is_empty() else candidates
	var ctx: CombatAIContext = _ctx() if context == null else context
	return CombatAI.decide(_snap(list), used, ctx, "", &"", morale)


func _ids(entries: Array) -> Array:
	return entries.map(func(entry: Dictionary) -> String: return String(entry["action_id"]))


func _sums_exactly(decision: Dictionary) -> bool:
	for entry in decision["candidates"]:
		var total: float = 0.0
		for id in CombatAI.CONSIDERATIONS:
			total += float(entry["terms"][String(id)]["contribution"])
		total += float(entry["target_bonus"]) + float(entry["order_bonus"]) + float(entry["survival_bonus"])
		if not is_equal_approx(total, float(entry["score"])):
			return false
	return true


func _scores(decision: Dictionary) -> Array:
	return decision["candidates"].map(func(entry: Dictionary) -> float: return float(entry["score"]))


# ================================================================ A — modelo

func _test_a_model() -> void:
	print("-- A: MoraleModel")
	_check(is_equal_approx(_eval()["value"], 100.0), "sin nada: la base")
	var mixed: Dictionary = _eval(["ally_died:a", "big_hit_taken:1"], 0.4, ["outnumbered"])
	_check(is_equal_approx(mixed["value"], 100.0 - 25.0 - 20.0 - 15.0), "base − eventos − salud − condiciones")
	_check(is_equal_approx(_eval(["ally_died:a", "ally_died:a"])["value"], 85.0), "el mismo evento penaliza una vez")
	_check(is_equal_approx(_eval(["ally_died:a", "ally_died:b"])["value"], 70.0), "cada muerte distinta penaliza")
	_check(is_equal_approx(_eval(["leader_died:boss"])["value"], 65.0), "muerte del líder: leader_died")
	_check(is_equal_approx(_eval([], 0.2)["penalties"]["health"], 30.0), "salud < 25 %: solo el tramo más alto")
	var reversed: Dictionary = _config()
	(reversed["health_tiers"] as Array).reverse()
	var swapped: Dictionary = MoraleModel.evaluate(reversed, {"hp_ratio": 0.2}, &"STEADY")
	_check(is_equal_approx(swapped["penalties"]["health"], 30.0), "el orden de los tramos no importa")
	_check(MoraleModel.is_outnumbered(1, 2) and not MoraleModel.is_outnumbered(2, 2), "outnumbered: menos aliados que oponentes")
	_check(is_equal_approx(_eval([], 1.0, ["outnumbered"])["value"], 85.0) and is_equal_approx(_eval()["value"], 100.0), "las condiciones no se acumulan: se recalculan")
	_check(MoraleModel.is_big_hit(_config(), 15.0, 60.0) and not MoraleModel.is_big_hit(_config(), 14.9, 60.0), "golpe grande: ≥ 25 % de los PV máximos")
	var inputs: Dictionary = {"events": ["ally_died:a"], "hp_ratio": 1.0, "conditions": []}
	var before: String = str(inputs)
	MoraleModel.evaluate(_config(), inputs, &"STEADY")
	_check(str(inputs) == before, "no modifica sus entradas")


# ================================================================ B — estados

func _test_b_states() -> void:
	print("-- B: estados e histéresis")
	_check(_eval(["ally_died:a", "ally_died:b"])["state"] == &"STEADY", "en el umbral (70) sigue STEADY")
	var shaken: Dictionary = _eval(["ally_died:a", "ally_died:b", "big_hit_taken:1"])
	_check(shaken["state"] == &"SHAKEN" and shaken["transition"]["from"] == "STEADY" and shaken["transition"]["to"] == "SHAKEN", "por debajo de shaken_enter: SHAKEN, con transición")
	var held: Dictionary = _eval(["ally_died:a", "big_hit_taken:1"], 1.0, [], &"SHAKEN")
	_check(held["state"] == &"SHAKEN" and held["transition"] == null, "en 75 no sale (histéresis) ni registra transición")
	_check(_eval(["ally_died:a"], 1.0, [], &"SHAKEN")["state"] == &"STEADY", "por encima de shaken_exit vuelve a STEADY")
	var broken: Dictionary = _eval(["leader_died:x", "ally_died:a", "ally_died:b"])
	_check(is_equal_approx(broken["value"], 35.0) and broken["state"] == &"BROKEN", "≤ broken: BROKEN")
	_check(_eval([], 1.0, [], &"BROKEN")["state"] == &"BROKEN", "BROKEN es terminal")
	var none: Dictionary = MoraleModel.evaluate({}, {"hp_ratio": 0.01}, &"STEADY")
	var beast: BehaviorProfile = BehaviorProfileRegistry.get_profile(&"beast")
	_check(beast.morale.is_empty() and not none["applicable"] and none["state"] == &"STEADY", "sin moral (beast): siempre STEADY")


# ================================================================ C — evaluador

func _test_c_evaluator() -> void:
	print("-- C: modificadores de SHAKEN")
	var plain: Dictionary = _decide(&"")
	var steady: Dictionary = _decide(&"STEADY")
	_check(_scores(plain) == _scores(steady) and plain["chosen"] == steady["chosen"] and plain["rng_state_after"] == steady["rng_state_after"], "STEADY: idéntico a un actor sin moral")
	_check(steady["morale_modifiers"].is_empty() and not steady["candidates"][0]["terms"]["expected_damage"].has("morale_mult"), "STEADY no añade multiplicadores al desglose")
	_check(plain["morale_state"] == null and steady["morale_state"] == "STEADY", "morale_state en la decisión")

	var profile: BehaviorProfile = _bandit()
	var mods: Dictionary = profile.morale["shaken_modifiers"]
	var shaken: Dictionary = _decide(&"SHAKEN", profile)
	_check(_sums_exactly(steady) and _sums_exactly(shaken), "el desglose suma exacto en STEADY y en SHAKEN")
	var attack_a: Dictionary = steady["candidates"][0]
	var attack_b: Dictionary = shaken["candidates"][0]
	_check(is_equal_approx(attack_b["terms"]["expected_damage"]["contribution"], attack_a["terms"]["expected_damage"]["contribution"] * float(mods["offensive_mult"])) and is_equal_approx(attack_b["terms"]["expected_damage"]["morale_mult"], float(mods["offensive_mult"])), "expected_damage multiplicado y anotado")
	_check(is_equal_approx(attack_b["terms"]["self_risk"]["contribution"], attack_a["terms"]["self_risk"]["contribution"] * float(mods["defensive_mult"])), "self_risk multiplicado")
	_check(is_equal_approx(attack_b["terms"]["threat_level"]["contribution"], attack_a["terms"]["threat_level"]["contribution"]), "threat_level sin cambios")
	_check(is_equal_approx(shaken["candidates"][1]["survival_bonus"], profile.survival_bonus * float(mods["defensive_mult"])), "survival_bonus multiplicado")
	_check(is_equal_approx(shaken["flexibility"], profile.decision_flexibility + float(mods["flexibility_add"])), "flexibility_add sumado")


# ================================================================ D — huida

func _test_d_flee() -> void:
	print("-- D: huida")
	var context: CombatAIContext = _ctx()
	var state_before: String = context.rng_state_string()
	var fled: Dictionary = _decide(&"BROKEN", null, [], context)
	_check(fled["kind"] == "morale_flee" and fled["chosen"]["action_id"] == FLEE and fled["chosen"]["target_ids"].is_empty(), "BROKEN + can_flee: morale_flee")
	_check(fled["candidates"].is_empty() and not fled["drew"] and context.rng_state_string() == state_before, "fuera del sorteo y sin consumir RNG")
	_check(CombatAI.format_decision(fled, "[t]").contains("Huida por moral"), "la huida sale en consola")

	var stubborn: BehaviorProfile = _bandit()
	stubborn.can_flee = false
	var fights: Dictionary = _decide(&"BROKEN", stubborn)
	_check(fights["kind"] == "evaluator" and not _ids(fights["candidates"]).has(FLEE) and not fights["morale_modifiers"].is_empty(), "BROKEN sin can_flee: combate con modificadores")
	_check(fights["discarded"].size() == 1 and fights["discarded"][0]["reason"] == "cannot_flee", "y la huida queda descartada con motivo")

	var no_skill: Dictionary = _decide(&"BROKEN", null, _candidates(false))
	_check(no_skill["kind"] == "evaluator" and not no_skill["morale_modifiers"].is_empty() and not (no_skill["chosen"] as Dictionary).is_empty(), "BROKEN sin candidata flee: se comporta como sin huida")

	for morale in [&"", &"STEADY", &"SHAKEN"]:
		var decision: Dictionary = _decide(morale)
		_check(not _ids(decision["candidates"]).has(FLEE) and decision["discarded"][0]["reason"] == "flee_not_broken", "fuera de BROKEN flee no se puntúa (%s)" % ("sin moral" if morale == &"" else String(morale)))


# ================================================================ E — tracker y turno

func _register(entity_id: String, definition_id: String) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	var definition: CharacterDefinition = Characters.get_character_definition(entity_id)
	Skills.register_entity_skills(entity_id, definition.skills.duplicate())


func _events(context: CombatAIContext, entity_id: String) -> Array:
	var keys: Array = context.get_state(entity_id).processed_morale_events.keys()
	keys.sort()
	return keys


func _on_morale_changed(enemy_id: String, state: StringName, details: Dictionary) -> void:
	_transitions.append({"id": enemy_id, "state": state, "details": details})


func _test_e_tracker_and_turn() -> void:
	print("-- E: MoraleTracker y evaluación en el turno")
	_register(PLAYER, PLAYER_DEFINITION)
	_register(E1, "telmori_warrior_weak")
	_register(E2, "telmori_warrior_weak")
	_register(E3, "telmori_warrior_weak")
	_register(WOLF, "telmori_wolf_base")
	var enemies: Array[String] = [E1, E2, E3, WOLF]
	var members: Array[String] = [PLAYER, E1, E2, E3, WOLF]
	GameLoop.turn_order = enemies
	GameLoop.participants = members

	var flee_ids: Array = Combat.get_candidates(E1).filter(func(c: Dictionary) -> bool: return (c["tags"] as Array).has(CombatTags.TAG_FLEE))
	_check(flee_ids.size() == 1 and flee_ids[0]["action_id"] == FLEE, "warrior_weak tiene huida como candidata")
	_check(Characters.get_character_definition(WOLF).skills.has(FLEE) == false, "el lobo no tiene huida en su kit")
	for definition_id in ["enemy_base", "telmori_warrior_base", "telmori_warrior_weak"]:
		_check(Characters.get_definition(definition_id).skills.has(FLEE), "%s tiene skill.enemy.flee" % definition_id)

	var context: CombatAIContext = _ctx()
	for entity_id in enemies:
		context.register_entity(entity_id)
	var bandit_base: float = float(context.get_state(E1).profile.morale["base"])
	_check(is_equal_approx(context.get_state(E1).morale_value, bandit_base), "el estado empieza en la base del perfil")
	var tracker := MoraleTracker.new()
	tracker.setup(context)

	var max_hp: float = Resources.get_resource_state(E1, "health").max_effective
	EventBus.character_damaged.emit(E1, max_hp * 0.1, max_hp * 0.9)
	_check(_events(context, E1).is_empty(), "un golpe pequeño no se anota")
	EventBus.character_damaged.emit(E1, max_hp * 0.3, max_hp * 0.6)
	EventBus.character_damaged.emit(E1, max_hp * 0.3, max_hp * 0.3)
	_check(_events(context, E1) == ["big_hit_taken:1", "big_hit_taken:2"] and _events(context, E2).is_empty(), "cada golpe grande cuenta, solo para el golpeado")
	EventBus.character_damaged.emit(E2, max_hp, 0.0)
	_check(_events(context, E2).is_empty(), "el que muere no recibe big_hit_taken")

	Resources.set_resource(E3, "health", 0.0)
	EventBus.character_died.emit(E3)
	EventBus.character_died.emit(E3)
	var died: String = "ally_died:%s" % E3
	_check(_events(context, E2) == [died] and _events(context, E1).has(died) and _events(context, E1).size() == 3, "ally_died una sola vez aunque la señal se repita")
	_check(_events(context, E3).is_empty(), "el muerto no se anota a sí mismo")

	var leader_definition: CharacterDefinition = Characters.get_definition("telmori_warrior_weak").duplicate_definition()
	leader_definition.is_leader = true
	Characters.get_character_state(E2).definition = leader_definition
	Resources.set_resource(E2, "health", 0.0)
	EventBus.character_died.emit(E2)
	_check(_events(context, E1).has("leader_died:%s" % E2) and not _events(context, E1).has("ally_died:%s" % E2), "la muerte del líder es leader_died y no ally_died")
	var copy: CharacterDefinition = Characters.get_character_definition(E2).duplicate_definition()
	_check(copy.is_leader and not Characters.get_definition("telmori_warrior_weak").is_leader, "is_leader se copia y por defecto es false")

	# Evaluación al empezar el turno (EnemyAI).
	EventBus.enemy_morale_changed.connect(_on_morale_changed)
	var ai := Node.new()
	ai.set_script(preload("res://core/combat/enemy_ai.gd"))
	ai.set("enemy_id", E1)
	ai.set("ai_context", context)
	add_child(ai)
	Resources.set_resource(E1, "health", max_hp * 0.2)
	_transitions.clear()
	ai.call("update_morale")
	var state: CombatAIState = context.get_state(E1)
	_check(state.morale_state == &"BROKEN" and _transitions.size() == 1 and _transitions[0]["details"]["state_before"] == "STEADY", "turno: transición STEADY → BROKEN con una señal")
	_check(is_equal_approx(_transitions[0]["details"]["value_after"], state.morale_value) and (_transitions[0]["details"]["events"] as Array).size() == 4, "la señal lleva valores y eventos")
	ai.call("update_morale")
	_check(_transitions.size() == 1, "sin cambio de estado no vuelve a emitir")

	var wolf_ai := Node.new()
	wolf_ai.set_script(preload("res://core/combat/enemy_ai.gd"))
	wolf_ai.set("enemy_id", WOLF)
	wolf_ai.set("ai_context", context)
	add_child(wolf_ai)
	Resources.set_resource(WOLF, "health", 1.0)
	wolf_ai.call("update_morale")
	_check(context.get_state(WOLF).morale_state == &"STEADY" and _transitions.size() == 1, "el lobo no evalúa moral")

	tracker.detach()
	tracker.detach()
	var count: int = _events(context, E1).size()
	EventBus.character_damaged.emit(E1, max_hp, 1.0)
	_check(not tracker.is_attached() and _events(context, E1).size() == count, "detach() desconecta y es idempotente")

	EventBus.enemy_morale_changed.disconnect(_on_morale_changed)
	ai.queue_free()
	wolf_ai.queue_free()
	for entity_id in [PLAYER, E1, E2, E3, WOLF]:
		EntityLifecycle.unregister_everywhere(entity_id)


# ================================================================ F — moral de grupo

func _test_f_group_morale_removed() -> void:
	print("-- F: sin moral de grupo")
	# Nombres partidos para que una búsqueda de los identificadores retirados dé 0.
	var check_name: String = "_check_group_" + "morale"
	var signal_name: String = "enemy_group_" + "fled"
	var field_name: String = "morale_threshold_" + "pct"
	_check(not GameLoop.has_method(check_name), "GameLoop sin comprobación de moral de grupo")
	_check(not EventBus.has_signal(signal_name), "EventBus sin la señal de huida de grupo")
	_check(CombatEncounterDefinition.new().get(field_name) == null, "el encuentro sin umbral de grupo")
	_check(EventBus.has_signal("enemy_morale_changed"), "EventBus con enemy_morale_changed")


# ================================================================ G — telemetría

func _count_files() -> int:
	var dir: DirAccess = DirAccess.open(TMP_DIR)
	return 0 if dir == null else dir.get_files().size()


func _clean_tmp() -> void:
	var dir: DirAccess = DirAccess.open(TMP_DIR)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


func _test_g_telemetry() -> void:
	print("-- G: telemetría")
	_clean_tmp()
	CombatTelemetry.log_dir = TMP_DIR
	CombatTelemetry.enabled = true
	var telemetry := CombatTelemetry.new()
	var opened: bool = telemetry.begin({})
	var recorder := CombatTelemetryRecorder.new()
	recorder.setup(telemetry)
	EventBus.enemy_morale_changed.emit(E1, &"BROKEN", {"value_before": 100.0, "value_after": 30.0, "state_before": "STEADY", "state_after": "BROKEN", "events": ["ally_died:x"], "conditions": []})
	EventBus.enemy_fled.emit(E1)
	EventBus.escape_succeeded.emit(PLAYER)
	recorder.detach()
	EventBus.enemy_fled.emit(E2)
	var path: String = telemetry.current_path()
	telemetry.end({})

	var records: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			records.append(parsed)
	var names: Array = records.map(func(record: Dictionary) -> String: return String(record["event"]))
	_check(opened and names == ["combat_start", "morale_change", "flee", "flee", "combat_end"], "morale_change y flee en el log; nada tras detach %s" % str(names))
	var ordered: bool = true
	for i in records.size():
		ordered = ordered and int(records[i]["event_seq"]) == i
	_check(ordered, "event_seq sin huecos")
	if records.size() == 5:
		_check(records[1]["enemy_id"] == E1 and records[1]["state_after"] == "BROKEN" and records[1]["events"] == ["ally_died:x"], "morale_change con id, estado y eventos")
		_check(records[2]["actor_id"] == E1 and records[2]["cause"] == "morale" and records[3]["cause"] == "player", "flee con actor y causa")

	_clean_tmp()
	var with_telemetry: Dictionary = _decide(&"SHAKEN")
	CombatTelemetry.enabled = false
	var off := CombatTelemetry.new()
	var off_opened: bool = off.begin({})
	var without: Dictionary = _decide(&"SHAKEN")
	off.end({})
	_check(not off_opened and _count_files() == 0, "enabled = false: sin fichero")
	_check(with_telemetry["chosen"] == without["chosen"] and with_telemetry["rng_state_after"] == without["rng_state_after"], "mismas decisiones con la telemetría desactivada")


# ================================================================ H — contratos

func _code_of(path: String) -> String:
	var code: String = ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		code += line.split("#")[0] + "\n"
	return code


func _test_h_contracts() -> void:
	print("-- H: contratos")
	_check(CombatTelemetry.AI_VERSION == "0.5.0", "AI_VERSION es 0.5.0")
	var impure: RegEx = RegEx.create_from_string("\\bCombat\\.|\\bResources\\.|\\bEventBus\\b|\\brand(f|i|f_range|i_range|omize)\\(|\\.rng\\b")
	_check(impure.search(_code_of("res://core/ai/morale_model.gd")) == null, "MoraleModel es puro")
	var private_access: RegEx = RegEx.create_from_string("[A-Za-z0-9_\\)\\]]\\._[A-Za-z]")
	var mark: String = "TEMPORAL " + "IA-4"
	var offenders: Array[String] = []
	var temporal: Array[String] = []
	var colors: Array[String] = []
	for path in SCANNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty():
			offenders.append("%s no legible" % path)
			continue
		if private_access.search(_code_of(path)) != null:
			offenders.append(path.get_file())
		if text.contains(mark):
			temporal.append(path.get_file())
		if text.contains("Color("):
			colors.append(path.get_file())
	_check(offenders.is_empty(), "sin acceso a miembros privados %s" % str(offenders))
	_check(temporal.is_empty(), "sin marcas temporales de IA-4 %s" % str(temporal))
	_check(colors.is_empty(), "sin Color(...) suelto %s" % str(colors))
