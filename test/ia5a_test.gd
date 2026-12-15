extends Node

## Héroe de pruebas: player_new ya no trae valores (Spike 30b).
const ReferenceHero = preload("res://test/tools/reference_hero.gd")
## Test IA-5a: kill_possible con solo información observable y banco de pruebas de combate.
## Ejecutar: abrir test/ia5a_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
## Bloques: A kill_possible · B jugador automático · C ejecutor y variantes · D informe · E contratos.
## No provoca advertencias a propósito. No juega combates completos (eso lo validan las series
## del ejecutor y los combates reales); comprueba las piezas y los contratos del banco.

const HERO: String = "ia5a_hero"
const FOE: String = "ia5a_foe"
const HERO_DEFINITION: String = "player_new"
const FOE_DEFINITION: String = "telmori_warrior_base"
const SKILL: String = "skill.attack.light"
const SCENARIOS_PATH: String = "res://test/tools/data/combat_scenarios.json"
const TMP_DIR: String = "user://ia5a_report_test"
# preload y no class_name: en headless la caché de clases globales no incluye ficheros nuevos
const SimPlayerScript = preload("res://test/tools/sim_player.gd")
const ReportScript = preload("res://test/tools/combat_report.gd")

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-5a TEST ===")
	_test_a_kill_possible()
	_test_b_auto_player()
	_test_c_runner_and_variants()
	_test_d_report()
	_test_e_contracts()
	for entity_id in [HERO, FOE]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
	print("=== IA-5a: %d OK · %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ================================================================ A: kill_possible (D1)

func _test_a_kill_possible() -> void:
	print("-- A: kill_possible solo con información observable")
	_register(HERO, HERO_DEFINITION, {"strength": 11.0, "dexterity": 11.0, "constitution": 13.0})
	_register(FOE, FOE_DEFINITION, {})

	var full: float = Resources.get_resource_amount(FOE, "health")
	var derived: float = AttributeResolver.resolve(FOE, "health_max")
	_check(is_equal_approx(full, derived), "a plena salud, PV = health_max (%.1f / %.1f)" % [full, derived])

	var best: float = _estimate().max_hit
	_check(best > 0.0, "el mejor golpe de referencia es positivo (%.1f)" % best)

	# Enemigo cuyo tope "badly_hurt" cabe en el mejor golpe y cuyo tope "hurt" no.
	_set_foe_constitution(roundf(best / 0.5 / 5.0))
	var hp_max: float = AttributeResolver.resolve(FOE, "health_max")
	best = _estimate().max_hit
	var badly: float = float(AIScales.get_value("hp_state_thresholds.badly_hurt", 0.3))
	var hurt: float = float(AIScales.get_value("hp_state_thresholds.hurt", 0.7))
	_check(badly * hp_max <= best and best < hurt * hp_max,
		"preparación: %.1f <= mejor golpe %.1f < %.1f" % [badly * hp_max, best, hurt * hp_max])

	_check(_kills_at(1.0), "badly_hurt (1 PV): se marca")
	_check(_kills_at(badly * hp_max - 0.5), "badly_hurt (borde superior): se marca")
	# Aquí la regla antigua (golpe >= PV reales) decía true: PV reales por debajo del mejor golpe.
	var low_hurt: float = badly * hp_max + 0.5
	_check(low_hurt < best and not _kills_at(low_hurt),
		"hurt con %.1f PV reales (menos que el golpe): NO se marca" % low_hurt)
	_check(not _kills_at(hurt * hp_max - 0.5), "hurt (borde superior): NO se marca")
	_check(not _kills_at(hp_max), "healthy: NO se marca")

	# Mucha vida máxima: casi muerto de verdad, pero el tope de su tramo no cabe en el golpe.
	_set_foe_constitution(40.0)
	_check(not _kills_at(1.0), "1 PV real con tramo alto (health_max %.0f): NO se marca" % AttributeResolver.resolve(FOE, "health_max"))

	# Muy poca vida máxima: se marca incluso sano.
	_set_foe_constitution(3.0)
	_check(_kills_at(Resources.get_resource_amount(FOE, "health")), "healthy con health_max %.0f: se marca" % AttributeResolver.resolve(FOE, "health_max"))

	var estimate: Dictionary = _estimate()
	_check(estimate.per_target.get(FOE, {}).get("kill_possible") == estimate.kill_possible,
		"per_target coincide con el objetivo principal")

	Resources.set_resource(FOE, "health", 0.0)
	var down: Dictionary = _estimate()
	_check(not down.kill_possible and not down.per_target.has(FOE), "caído: ni se estima ni se marca")


# ================================================================ B: jugador automático

func _test_b_auto_player() -> void:
	print("-- B: jugador automático (solo pruebas)")
	var policy: Dictionary = SimPlayerScript.load_policy()
	var attack_order: Array = policy.get("attack_order", [])
	var fallback: Array = policy.get("fallback", [])
	_check(not attack_order.is_empty() and not fallback.is_empty(), "la política de datos trae ataques y fallback")
	_check(policy.get("flee", true) == false, "la política de datos no permite huir")
	var all_known: bool = true
	for skill_id in attack_order + fallback:
		# defend/flee son acciones especiales del combate (no tienen .tres propio).
		var is_special: bool = String(skill_id) in ["skill.combat.defend", "skill.combat.flee"]
		if not is_special and Skills.get_skill_definition(String(skill_id)) == null:
			all_known = false
	_check(all_known, "todas las skills de la política existen como definiciones")

	_register(HERO, HERO_DEFINITION, {"strength": 11.0, "dexterity": 11.0, "constitution": 13.0})
	var connections_before: int = EventBus.turn_phase_changed.get_connections().size()
	var sim: Node = SimPlayerScript.new()
	sim.player_id = HERO
	add_child(sim)

	# Nunca elige lo que Skills.can_use rechaza ni lo que el protagonista no tiene.
	sim.setup({"attack_order": ["skill.test.inexistente"], "fallback": []})
	_check(sim.preview_choice(false) == "", "una skill que no tiene no se elige")
	sim.setup({"attack_order": ["skill.test.inexistente", SKILL], "fallback": []})
	var expected: String = SKILL if (Skills.has_skill(HERO, SKILL) and Skills.can_use(HERO, SKILL)) else ""
	_check(sim.preview_choice(false) == expected, "salta lo inexistente y elige la primera disponible (%s)" % expected)
	sim.setup({"attack_order": [], "fallback": [SKILL]})
	_check(sim.preview_choice(false) == expected and sim.preview_choice(true) == expected,
		"sin ataques, usa el fallback")

	_check(sim.is_attached(), "tras setup() escucha las fases del turno")
	_check(EventBus.turn_phase_changed.get_connections().size() == connections_before + 1, "una sola conexión a turn_phase_changed")
	sim.setup({})
	_check(EventBus.turn_phase_changed.get_connections().size() == connections_before + 1, "setup() repetido no duplica la conexión")
	sim.detach()
	_check(not sim.is_attached() and EventBus.turn_phase_changed.get_connections().size() == connections_before,
		"detach() la retira por completo")
	sim.queue_free()

	# Jamás en producción: ningún código del juego lo conoce.
	var offenders: Array[String] = []
	var production_files: Array[String] = _source_files(["res://core", "res://scenes", "res://ui"], PackedStringArray(["gd", "tscn", "tres"]))
	for token in _forbidden_in_production():
		for path in production_files:
			if _read(path).contains(token):
				offenders.append("%s → %s" % [path, token])
	_check(offenders.is_empty(), "ningún fichero de core/scenes/ui referencia el banco de pruebas %s" % str(offenders))


func _forbidden_in_production() -> Array[String]:
	return ["SimPlayer", "CombatSimRunner", "CombatReport", "res://test/tools", "combat_sim"]


# ================================================================ C: ejecutor y variantes

func _test_c_runner_and_variants() -> void:
	print("-- C: ejecutor, escenarios y variantes")
	# Inyección: por defecto no cambia nada y clear() lo restaura.
	var saved: Array = [CombatRunOverrides.ai_seed, CombatRunOverrides.combat_seed, CombatRunOverrides.run_label, CombatRunOverrides.max_files]
	CombatRunOverrides.clear()
	_check(CombatRunOverrides.ai_seed == null and CombatRunOverrides.combat_seed == null
		and CombatRunOverrides.run_label == "" and CombatRunOverrides.max_files == 0
		and CombatRunOverrides.combat_seed_text() == null, "valores por defecto = juego normal")
	CombatRunOverrides.ai_seed = 42
	CombatRunOverrides.combat_seed = 1234567890123
	CombatRunOverrides.run_label = "x"
	CombatRunOverrides.max_files = -1
	_check(CombatRunOverrides.combat_seed_text() == "1234567890123", "la semilla de combate se registra como texto")
	CombatRunOverrides.clear()
	_check(CombatRunOverrides.ai_seed == null and CombatRunOverrides.combat_seed == null
		and CombatRunOverrides.run_label == "" and CombatRunOverrides.max_files == 0, "clear() restaura los valores")
	CombatRunOverrides.ai_seed = saved[0]
	CombatRunOverrides.combat_seed = saved[1]
	CombatRunOverrides.run_label = saved[2]
	CombatRunOverrides.max_files = saved[3]

	# Datos de escenarios.
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCENARIOS_PATH))
	_check(typeof(parsed) == TYPE_DICTIONARY, "combat_scenarios.json se lee")
	var data: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	var defaults: Dictionary = data.get("defaults", {})
	_check(int(defaults.get("round_limit", 0)) > 0 and int(defaults.get("frame_limit", 0)) > 0
		and float(defaults.get("presentation_time_scale", -1.0)) == 0.0, "límites de ronda y de fotogramas, sin presentación")
	var scenarios: Dictionary = data.get("scenarios", {})
	var problems: Array[String] = []
	for scenario_id in scenarios:
		var scenario: Dictionary = scenarios[scenario_id]
		var kind: String = String(scenario.get("kind", ""))
		if kind == "synthetic":
			var groups: Array = scenario.get("groups", [])
			if groups.is_empty():
				problems.append("%s sin grupos" % scenario_id)
			for group in groups:
				if not Characters.has_definition(String(group.get("definition", ""))) or int(group.get("count", 0)) <= 0:
					problems.append("%s: grupo inválido" % scenario_id)
		elif kind == "real":
			var source: Dictionary = scenario.get("source", {})
			var scene_path: String = "res://data/narrative_scenes/%s.json" % String(source.get("scene", ""))
			var scene_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(scene_path))
			var ids: Array = []
			if typeof(scene_data) == TYPE_DICTIONARY:
				var options: Array = (scene_data as Dictionary).get("options", [])
				var option_index: int = int(source.get("option", 0))
				if option_index < options.size():
					var outcome: Dictionary = (options[option_index] as Dictionary).get(String(source.get("outcome", "")), {})
					ids = outcome.get("combat_enemy_ids", [])
			if ids.is_empty():
				problems.append("%s: el encuentro real no tiene enemigos" % scenario_id)
		elif kind == "chain":
			var steps: Array = scenario.get("steps", [])
			if steps.is_empty():
				problems.append("%s: cadena sin pasos" % scenario_id)
			for step in steps:
				var step_kind: String = String((scenarios.get(String(step), {}) as Dictionary).get("kind", ""))
				if not step_kind in ["synthetic", "real"]:
					problems.append("%s: paso inválido %s" % [scenario_id, str(step)])
		else:
			problems.append("%s: kind desconocido" % scenario_id)
	_check(not scenarios.is_empty() and problems.is_empty(), "todos los escenarios son resolubles %s" % str(problems))

	var variants: Dictionary = data.get("variants", {})
	var variants_ok: bool = true
	for variant_id in variants:
		var armor: Variant = (variants[variant_id] as Dictionary).get("armor_rating", null)
		if not (armor is float or armor is int) or float(armor) < 0.0:
			variants_ok = false
	_check(variants_ok and variants.has("armor_0") and variants.has("armor_3")
		and variants.has("armor_6") and variants.has("armor_12"), "variantes de armadura 0, 3, 6 y 12 bien formadas")

	# La variante de armadura: un modificador "override" de equipo, y el escenario lo refleja.
	_register(HERO, HERO_DEFINITION, {"strength": 11.0, "dexterity": 11.0, "constitution": 13.0})
	_check(is_equal_approx(AttributeResolver.resolve(HERO, "armor_rating", {}), 0.0), "sin equipo, armor_rating = 0")
	_armor_override(HERO, 6.0)
	_check(is_equal_approx(AttributeResolver.resolve(HERO, "armor_rating", {}), 6.0), "override 6 → armor_rating = 6")
	var with_six: Dictionary = CombatTelemetryHeader.combatant_scenario(HERO)
	_check(is_equal_approx(float(with_six.get("armor_rating", -1.0)), 6.0), "el escenario del log recoge armor_rating")
	_armor_override(HERO, 0.0)
	_check(is_equal_approx(AttributeResolver.resolve(HERO, "armor_rating", {}), 0.0), "un override posterior gana")
	_check(CombatTelemetryHeader.combatant_scenario(HERO) != with_six, "otra armadura ⇒ otro escenario (otro scenario_hash)")

	# La telemetría observa: construir la cabecera no consume el RNG global.
	seed(77)
	var expected_draw: int = randi()
	seed(77)
	CombatTelemetryHeader.combatant_scenario(HERO)
	CombatTelemetryHeader.build_scenario({"ally": [HERO]})
	_check(randi() == expected_draw, "construir el escenario del log no consume RNG")


func _armor_override(entity_id: String, value: float) -> void:
	var modifier: ModifierDefinition = ModifierDefinition.new()
	modifier.target = "attribute.armor_rating"
	modifier.operation = "override"
	modifier.value = value
	modifier.condition = "equipped"
	Characters.add_equipped_modifier(entity_id, modifier)


# ================================================================ D: informe de métricas

func _test_d_report() -> void:
	print("-- D: informe de métricas")
	var lines: PackedStringArray = _sample_combat("h1", false)
	var rec: Dictionary = ReportScript.parse_combat(lines, "combat_a.jsonl")
	_check(rec["hash"] == "h1" and rec["outcome"] == "victory" and int(rec["rounds"]) == 4, "cabecera y cierre: hash, desenlace y rondas")
	_check(int(rec["event_seq_gaps"]) == 0 and int(rec["decision_seq_gaps"]) == 0 and (rec["problems"] as Array).is_empty(),
		"un combate íntegro no tiene huecos ni problemas")
	_check(rec["actions"].has("bandit") and rec["actions"].has("soldier") and not rec["actions"].has("?"),
		"el refuerzo toma su perfil de su primera decisión (sin perfil '?')")
	_check(is_equal_approx(float(rec["damage"].get("player", 0.0)), 20.0), "daño total del protagonista")
	_check(is_equal_approx(float(rec["stamina"].get("bandit:stamina", 0.0)), 5.0), "recursos consumidos por perfil")
	var bandit: Dictionary = rec["hits"].get("bandit", {})
	_check(int(bandit.get("attacks", 0)) == 2 and int(bandit.get("misses", 0)) == 1 and int(bandit.get("hits", 0)) == 1
		and int(bandit.get("floor", 0)) == 1, "daño por ataque: 2 intentos, 1 fallo, 1 impacto al mínimo aplicado (la defensa no cuenta)")
	var soldier: Dictionary = rec["hits"].get("soldier", {})
	_check(int(soldier.get("hits", 0)) == 2 and int(soldier.get("applied_hits", 0)) == 2 and int(soldier.get("floor", 0)) == 1
		and int(soldier["buckets"].get("6-12", 0)) == 1 and int(soldier["buckets"].get("1", 0)) == 1,
		"el tramo y el mínimo se miden con el daño APLICADO (8 bruto → 8 aplicado; 8 bruto → 1 aplicado)")
	_check(is_equal_approx(float(soldier.get("raw_sum", 0.0)), 16.0) and is_equal_approx(float(soldier.get("applied_sum", 0.0)), 9.0),
		"el daño bruto y el aplicado se suman por separado")
	_check(int(rec["enemies_total"]) == 1 and int(rec["enemies_fled"]) == 1, "enemigos totales y huidos")
	_check(is_equal_approx(float(rec["player_hp_ratio"]), 0.65), "PV finales del protagonista (health / health_max)")

	var broken: PackedStringArray = lines.duplicate()
	broken.remove_at(3)
	_check(int(ReportScript.parse_combat(broken, "combat_b.jsonl")["event_seq_gaps"]) > 0, "un hueco en event_seq se detecta")

	# Agregación: nunca se mezclan scenario_hash distintos.
	var other: Dictionary = ReportScript.parse_combat(_sample_combat("h2", false), "combat_c.jsonl")
	var aggregated: Dictionary = ReportScript.aggregate([rec, rec])
	_check(int(aggregated["n"]) == 2 and int(aggregated["outcomes"]["victory"]) == 2
		and int(aggregated["hit_stats_by_profile"]["bandit"]["attacks"]) == 4, "agrega combates del mismo hash")
	_check(ReportScript.aggregate([rec, other]).has("error"), "se niega a agregar hashes distintos")
	_check(ReportScript.group_by_hash([rec, other, rec]).size() == 2, "group_by_hash separa por scenario_hash")

	# Carpeta: git_dirty excluido por defecto y runs.jsonl manda sobre el desenlace.
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	_write_text("%s/combat_a.jsonl" % TMP_DIR, "\n".join(_sample_combat("h1", false)))
	_write_text("%s/combat_b.jsonl" % TMP_DIR, "\n".join(_sample_combat("h1", true)))
	_write_text("%s/runs.jsonl" % TMP_DIR, JSON.stringify({"scenario": "s1", "outcome": "cut", "cut": true, "log_files": ["combat_a.jsonl"]}) + "\n")
	var clean: Dictionary = ReportScript.load_dir(TMP_DIR, false)
	_check(clean["records"].size() == 1 and int(clean["skipped_dirty"]) == 1, "git_dirty se excluye por defecto")
	_check(ReportScript.load_dir(TMP_DIR, true)["records"].size() == 2, "con --include-dirty entran los dos")
	var first: Dictionary = clean["records"][0]
	_check(first["outcome"] == "cut" and bool(first["cut"]) and first["scenario"] == "s1", "runs.jsonl manda: un combate cortado cuenta como cortado")
	var markdown: String = ReportScript.render_markdown(ReportScript.build_report(TMP_DIR, true), "t")
	_check(markdown.contains("Daño por ataque") and markdown.contains("Distribución de rondas") and not markdown.contains("`?`"),
		"el informe en markdown trae daño por ataque y no tiene perfil '?'")
	var tmp_access: DirAccess = DirAccess.open(TMP_DIR)
	for file_name in tmp_access.get_files():
		tmp_access.remove(file_name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_DIR))


## Un combate mínimo con la forma real de los logs (sobre, `sides`, decisiones, resultados, cierre).
func _sample_combat(hash_text: String, dirty: bool) -> PackedStringArray:
	var entries: Array = [
		["combat_start", {
			"version": {"scenario_hash": hash_text, "git_dirty": dirty, "ai_version": "0.5.1", "run_label": "t"},
			"sides": {
				"ally": [{"id": "player", "profile_id": null}, {"id": "companion_mira", "profile_id": "companion"}],
				"enemy": [{"id": "e1", "profile_id": "bandit"}],
			},
			"mira_order": "attack_weakest",
		}],
		["decision", {"decision_seq": 0, "actor_id": "e1", "profile_id": "bandit", "order_id": ""}],
		["action_result", {"status": "OK", "actor_id": "e1", "action_id": "skill.enemy.basic_attack", "target_ids": ["player"],
			"damage": 1.0, "success": true, "skill_tags": ["enemy", "attack"], "cost": {"stamina": 5},
			"before": {"target_health": 100.0, "actor_stamina": 50.0}, "after": {"target_health": 99.0, "actor_stamina": 45.0}}],
		["action_result", {"status": "OK", "actor_id": "e1", "action_id": "skill.enemy.basic_attack", "target_ids": ["player"],
			"damage": 0.0, "success": false, "skill_tags": ["enemy", "attack"],
			"before": {"target_health": 99.0}, "after": {"target_health": 99.0}}],
		["action_result", {"status": "OK", "actor_id": "e1", "action_id": "skill.enemy.defend", "target_ids": [],
			"damage": null, "success": true, "skill_tags": ["enemy", "defend"]}],
		["decision", {"decision_seq": 1, "actor_id": "e2", "profile_id": "soldier", "order_id": ""}],
		["action_result", {"status": "OK", "actor_id": "e2", "action_id": "skill.enemy.basic_attack", "target_ids": ["player"],
			"damage": 8.0, "success": true, "skill_tags": ["enemy", "attack"],
			"before": {"target_health": 99.0}, "after": {"target_health": 91.0}}],
		# Bruto 8 pero la armadura lo deja en 1: es un impacto al mínimo (aplicado), no uno de 6-12.
		["action_result", {"status": "OK", "actor_id": "e2", "action_id": "skill.enemy.basic_attack", "target_ids": ["player"],
			"damage": 8.0, "success": true, "skill_tags": ["enemy", "attack"],
			"before": {"target_health": 91.0}, "after": {"target_health": 90.0}}],
		["action_result", {"status": "OK", "actor_id": "player", "action_id": "skill.attack.light", "target_ids": ["e1"],
			"damage": 20.0, "success": true, "skill_tags": ["attack", "melee"],
			"before": {"target_health": 50.0}, "after": {"target_health": 30.0}}],
		["combat_end", {"outcome": "victory", "rounds": 4, "statuses": [
			{"id": "player", "side": "player", "status": "ALIVE", "health": 65, "health_max": 100},
			{"id": "e1", "side": "enemy", "status": "FLED"},
		]}],
	]
	var result: PackedStringArray = PackedStringArray()
	for i in entries.size():
		var record: Dictionary = {"event": entries[i][0], "event_seq": i, "elapsed_ms": i * 10, "round": 1}
		record.merge(entries[i][1])
		result.append(JSON.stringify(record))
	return result


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()


# ================================================================ E: contratos

func _test_e_contracts() -> void:
	print("-- E: contratos del banco")
	_check(CombatTelemetry.AI_VERSION == "0.6.0", "AI_VERSION = 0.6.0")
	_check(_read("res://docs/ai_changelog.md").contains("0.5.1"), "ai_changelog.md recoge la 0.5.1")

	var tool_files: Array[String] = _source_files(["res://test/tools"], PackedStringArray(["gd"]))
	_check(tool_files.size() >= 4, "el banco tiene sus ficheros en test/tools (%d)" % tool_files.size())

	# Sin colores ni acceso a miembros privados de otros sistemas en las herramientas.
	var color_token: String = "Col" + "or("
	var private_access: RegEx = RegEx.create_from_string("\\b(Combat|Resources|Skills|Characters|GameLoop|Party|Equipment|Inventory|EventBus)\\._\\w")
	var color_hits: Array[String] = []
	var private_hits: Array[String] = []
	for path in tool_files:
		var text: String = _read(path)
		if text.contains(color_token):
			color_hits.append(path)
		if private_access.search(text) != null:
			private_hits.append(path)
	_check(color_hits.is_empty(), "las herramientas no usan colores sueltos %s" % str(color_hits))
	_check(private_hits.is_empty(), "las herramientas no acceden a miembros privados de otros sistemas %s" % str(private_hits))

	# Código temporal retirado.
	var temporary_token: String = "TEMPORAL " + "IA-5"
	var temporary_hits: Array[String] = []
	for path in _source_files(["res://core", "res://scenes", "res://ui", "res://test"], PackedStringArray(["gd", "tscn"])):
		if _read(path).contains(temporary_token):
			temporary_hits.append(path)
	_check(temporary_hits.is_empty(), "no queda código marcado como temporal de IA-5 %s" % str(temporary_hits))

	# La telemetría solo observa: nada de await en su código.
	var await_hits: Array[String] = []
	for path in _source_files(["res://core/ai"], PackedStringArray(["gd"])):
		if not path.get_file().begins_with("combat_telemetry"):
			continue
		for line in _read(path).split("\n"):
			if String(line).split("#")[0].contains("await "):
				await_hits.append(path)
				break
	_check(await_hits.is_empty(), "la telemetría no usa await %s" % str(await_hits))


# ================================================================ utilidades

func _register(entity_id: String, definition_id: String, attributes: Dictionary) -> void:
	if Characters.has_entity(entity_id):
		EntityLifecycle.unregister_everywhere(entity_id)
	Characters.register_entity(entity_id, definition_id)
	Resources.register_entity(entity_id)
	for attribute_id in attributes:
		Characters.set_base_attribute(entity_id, attribute_id, attributes[attribute_id])
	Resources.restore_resource(entity_id, "health")   # el máximo cambió con la constitución
	if definition_id == HERO_DEFINITION:
		ReferenceHero.apply_values(entity_id)
		Skills.register_entity_skills(entity_id, ReferenceHero.skills())
	else:
		Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)


## Vuelve a registrar al enemigo con otra constitución, a plena salud.
func _set_foe_constitution(value: float) -> void:
	_register(FOE, FOE_DEFINITION, {"constitution": value})


func _estimate() -> Dictionary:
	return Combat.estimate_damage(HERO, FOE, SKILL)


## kill_possible con los PV reales del enemigo fijados a `hp`.
func _kills_at(hp: float) -> bool:
	Resources.set_resource(FOE, "health", hp)
	return _estimate().kill_possible


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path)


## Ficheros con alguna de las extensiones, recursivos, bajo cada raíz.
func _source_files(roots: Array, extensions: PackedStringArray) -> Array[String]:
	var found: Array[String] = []
	for root in roots:
		var dir: DirAccess = DirAccess.open(String(root))
		if dir == null:
			continue
		for sub in dir.get_directories():
			if not String(sub).begins_with("."):
				found.append_array(_source_files(["%s/%s" % [root, sub]], extensions))
		for file_name in dir.get_files():
			if file_name.get_extension() in extensions:
				found.append("%s/%s" % [root, file_name])
	return found
