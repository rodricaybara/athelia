extends Node
## Test M-2C.1a (herramientas, parte 2): equipar armas desde el simulador, muestreo observacional,
## CombatReport sobre datos sintéticos y «el muestreo no altera los eventos» (dos series reales de
## 2 combates, con y sin muestreo, comparadas evento a evento).
## Ejecutar: abrir test/iam2c1a_tools_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2c1a_tools

const PLAYER: String = "player"
const PLAYER_DEFINITION: String = "player_new"
const E1: String = "iam2c1a_t_e1"
const SELECT: int = GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT
const RunnerScript = preload("res://test/tools/combat_sim_runner.gd")
const BankHeroScript = preload("res://test/tools/bank_hero.gd")
const SamplerScript = preload("res://test/tools/board_sampler.gd")
const ReportScript = preload("res://test/tools/combat_report.gd")
const MetricsScript = preload("res://test/tools/combat_metrics.gd")
const SCENARIOS_PATH: String = "res://test/tools/data/combat_scenarios.json"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_range: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_movement: Array[String] = Combat.ai_movement_roles.duplicate()
	GameLoop.presentation_time_scale = 0.0

	print("=== IA-M2C1A (herramientas, parte 2) TEST ===")
	_test_report_synthetic()
	_test_bank()
	await _test_weapons()
	await _test_sampler()
	await _test_sampling_does_not_change_events()

	Combat.range_enforced_roles = saved_range
	Combat.ai_movement_roles = saved_movement
	await _end_combat()
	GameLoop.presentation_time_scale = saved_scale
	CombatTelemetry.enabled = saved_enabled
	print("=== IA-M2C1A (herramientas, parte 2): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _end_combat() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")
	for i in 5:
		await get_tree().process_frame
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


# ================================================================ CombatReport sobre datos sintéticos (11)

func _line(seq: int, event: String, round_number: int, extra: Dictionary) -> String:
	var data: Dictionary = {"event": event, "event_seq": seq, "round": round_number, "elapsed_ms": seq * 10}
	data.merge(extra, true)
	return JSON.stringify(data)


func _synthetic_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(_line(0, "combat_start", 0, {
		"version": {"scenario_hash": "h1", "run_label": "t", "ai_version": "0.6.0", "git_dirty": false},
		"sides": {
			"ally": [{"id": "player"}, {"id": "companion_mira", "profile_id": "mira"}],
			"enemy": [{"id": "w1", "profile_id": "soldier"}, {"id": "w2", "profile_id": "soldier"}]}}))
	lines.append(_line(1, "move", 1, {"actor_id": "w1", "from": [9, 5], "to": [7, 5], "cost": 2}))
	lines.append(_line(2, "move", 1, {"actor_id": "player", "from": [2, 5], "to": [3, 5], "cost": 1}))
	lines.append(_line(3, "action_result", 1, {"status": "SKIPPED", "actor_id": "w2", "reason_code": "NO_TARGET_IN_RANGE", "reserve": true, "skill_tags": []}))
	lines.append(_line(4, "action_result", 2, {"status": "OK", "actor_id": "w1", "action_id": "skill.enemy.bite", "skill_tags": ["attack", "melee"],
		"target_ids": ["player"], "damage": 6.0, "before": {"target_health": 30.0}, "after": {"target_health": 25.0}}))
	lines.append(_line(5, "action_result", 3, {"status": "OK", "actor_id": "player", "action_id": "skill.attack.aimed_shot", "skill_tags": ["attack", "ranged"],
		"target_ids": ["w1"], "damage": 14.0, "before": {"target_health": 20.0}, "after": {"target_health": 8.0}}))
	lines.append(_line(6, "action_result", 3, {"status": "OK", "actor_id": "companion_mira", "action_id": "skill.attack.light", "skill_tags": ["attack", "melee"],
		"target_ids": ["w1"], "damage": 3.0, "before": {"target_health": 8.0}, "after": {"target_health": 5.0}}))
	lines.append(_line(7, "combat_end", 3, {"outcome": "defeat", "rounds": 3, "statuses": [
		{"id": "player", "side": "ally", "status": "INCAPACITATED", "health": 0, "health_max": 50},
		{"id": "companion_mira", "side": "ally", "status": "ALIVE", "health": 10, "health_max": 40},
		{"id": "w1", "side": "enemy", "status": "ALIVE"}]}))
	return lines


func _test_report_synthetic() -> void:
	print("-- CombatReport sobre datos sintéticos conocidos")
	var rec: Dictionary = ReportScript.parse_combat(_synthetic_lines(), "synthetic.jsonl")
	var m: Dictionary = rec["m2c"]
	_check(rec["problems"].is_empty(), "el combate sintético es íntegro (sin problemas de secuencia)")
	_check(m["moves"]["enemy"]["n"] == 1 and m["moves"]["enemy"]["cells"] == 2, "movimientos enemigos: 1 evento, 2 celdas")
	_check(m["moves"]["ally"]["n"] == 1 and m["moves"]["ally"]["cells"] == 1, "movimientos aliados: 1 evento, 1 celda")
	_check(m["first_attack"]["round"] == 2 and m["first_attack"]["by"] == "enemy", "primer ataque: ronda 2, por un enemigo (el SKIPPED no cuenta)")
	_check(is_equal_approx(float(m["damage"]["enemy"]["melee"]), 5.0), "daño aplicado enemigo melé = 5 (PV antes − después, no el bruto)")
	_check(is_equal_approx(float(m["damage"]["ally"]["ranged"]), 12.0), "daño aliado a distancia = 12")
	_check(is_equal_approx(float(m["damage"]["ally"]["melee"]), 3.0), "daño aliado melé = 3 (compañero)")
	_check(is_equal_approx(float(m["received_by_round"].get("2", 0.0)), 5.0) and m["received_by_round"].size() == 1, "daño recibido por los aliados por ronda: ronda 2 = 5")
	_check(m["reserves"]["enemy"] == 1 and m["reserves"]["ally"] == 0, "una reserva enemiga")
	_check(m["skipped"].get("NO_TARGET_IN_RANGE", 0) == 1, "SKIPPED por reason_code")
	_check(m["incap"]["allies"] == 2 and m["incap"]["incapacitated"] == 1, "tasa de incapacitados: 1 de 2 aliados")

	# Un combate cortado se informa por separado y no entra en las medias de tiempo
	rec["cut"] = true
	rec["cut_reason"] = "round_limit"
	rec["run_player"] = {"waits": 3, "moves": 2, "retries": 4, "fallbacks": 1, "rejections": 4, "hp_lost": 20.0}
	var done: Dictionary = rec.duplicate(true)
	done["cut"] = false
	done["outcome"] = "victory"
	done["run_player"] = {"hp_lost": 0.0, "kite_retreat_attack": 2, "kite_retreat_no_attack": 1, "kite_damage_after_retreat": 7.0}
	done["sampling"] = {"counts": {"turns": 4, "turns_without_target": 2, "reserve_distance": 1, "reserve_no_offense": 1},
		"without_target_by_reason": {"blocked": 1, "no_offensive_action": 1}, "violation_count": 0}
	var agg: Dictionary = MetricsScript.aggregate([rec, done])
	_check(agg["combats"] == 2 and agg["cut"] == 1 and agg["complete"] == 1, "agregado: 2 combates, 1 cortado, 1 completo")
	_check(agg["first_attack_rounds"] == [2], "el combate cortado no entra en la ronda del primer ataque")
	_check(agg["player"]["rejections"] == 4 and agg["player"]["won_without_damage"] == 1 and agg["player"]["wins"] == 1, "rechazos y victorias sin recibir daño")
	_check(agg["player"]["kite_retreat_attack"] == 2 and agg["player"]["kite_retreat_no_attack"] == 1, "métricas de kite")
	_check(agg["sampling"]["turns_without_target"] == 2 and agg["sampling"]["without_target_by_reason"].get("blocked", 0) == 1, "muestreo: turnos sin objetivo y motivo")
	var out: PackedStringArray = PackedStringArray()
	MetricsScript.render(out, agg)
	var text: String = "\n".join(out)
	_check(text.contains("Movimiento y alcance") and text.contains("cortados"), "el informe en markdown incluye la sección")
	var full: Dictionary = ReportScript.aggregate([ReportScript.parse_combat(_synthetic_lines(), "a.jsonl")])
	_check(full.has("m2c") and not full.has("error"), "CombatReport.aggregate incluye m2c sin romper lo anterior")


func _test_bank() -> void:
	print("-- banco de héroes")
	var ids: Array = BankHeroScript.hero_ids()
	_check(ids.has("herder_throw") and ids.has("artist_weak") and ids.size() == 11, "el banco tiene 11 héroes, con herder_throw")
	var plan: Dictionary = BankHeroScript.plan("herder_throw", "b")
	_check(not plan.is_empty() and String(plan["weapon"]) == "javelin", "herder_throw lleva la jabalina")
	_check(String(plan["selection"]["choices"].get("ranged", "")) == "throw", "y elige lo arrojadizo")
	_check(String(BankHeroScript.plan("warrior", "b")["weapon"]) == "", "el resto de héroes no cambia: sin arma propia en el banco")


# ================================================================ armas (9)

func _hero(hero_id: String, weapon_id: String) -> Node:
	var runner: Node = RunnerScript.new()
	runner._data = RunnerScript._load_json(SCENARIOS_PATH)
	runner._bank_plan = BankHeroScript.plan(hero_id, "b")
	runner._weapon_id = weapon_id if not weapon_id.is_empty() else String(runner._bank_plan.get("weapon", ""))
	runner._hero_id = hero_id
	await _end_combat()
	SessionReset.apply()
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	for i in 3:
		await get_tree().process_frame
	runner._create_player()
	return runner


func _best_range(runner: Node) -> int:
	var best: int = 0
	for skill_id in (runner._weapon_info.get("range_by_skill", {}) as Dictionary):
		best = maxi(best, int(runner._weapon_info["range_by_skill"][skill_id]))
	return best


func _test_weapons() -> void:
	print("-- equipar armas (alcance resultante por héroe; los valores salen de los .tres y de las acciones del héroe)")
	var cases: Array = [
		["warrior", "iron_sword", 1],
		["warrior", "enchanted_spear", 2],
		["herder_throw", "", 4],
		["hunter", "shortbow", 8],
	]
	for entry: Array in cases:
		var runner: Node = await _hero(String(entry[0]), String(entry[1]))
		var weapon_text: String = String(runner._weapon_id)
		_check(String(runner._fatal).is_empty(), "%s + %s: se equipa sin error (%s)" % [entry[0], weapon_text, runner._fatal])
		_check(Equipment.get_equipped_item(PLAYER, "weapon") == weapon_text, "%s: el arma queda equipada" % entry[0])
		_check(_best_range(runner) == int(entry[2]), "%s + %s: alcance %d (acciones: %s)" % [entry[0], weapon_text, int(entry[2]), str(runner._weapon_info.get("range_by_skill", {}))])
		_check(String(runner._weapon_info.get("id", "")) == weapon_text, "%s: el arma queda registrada para la serie" % entry[0])
		runner.free()

	# Rechazos claros: nada se fuerza
	for bad: Array in [["no_such_weapon", "objeto desconocido"], ["leather_armor", "no es un arma"], ["health_potion", "no es un arma"]]:
		var runner: Node = await _hero("warrior", String(bad[0]))
		_check(String(runner._fatal).begins_with("weapon_error") and String(runner._fatal).contains(String(bad[1])),
				"«%s» se rechaza con un mensaje claro (%s)" % [bad[0], runner._fatal])
		_check(runner._weapon_info.is_empty(), "y no queda registrada como arma")
		runner.free()

	# Matriz de compatibilidad (informativa + coherencia): cada pareja se acepta o se rechaza con un motivo explícito.
	print("   matriz héroe × arma (A = aceptada con alcance, R = rechazada):")
	var weapons: Array = ["iron_sword", "enchanted_spear", "javelin", "shortbow"]
	var coherent: bool = true
	var rejected_wrong: int = 0
	for hero_id in ["warrior", "artist", "fisher", "hunter"]:
		var row: PackedStringArray = PackedStringArray()
		for weapon_id in weapons:
			var runner: Node = await _hero(String(hero_id), String(weapon_id))
			if String(runner._fatal).is_empty():
				row.append("%s=A%d" % [weapon_id, _best_range(runner)])
			else:
				row.append("%s=R" % weapon_id)
				if String(runner._fatal).contains("WRONG_WEAPON"):
					rejected_wrong += 1
				coherent = coherent and String(runner._fatal).begins_with("weapon_error")
			runner.free()
		print("   %-8s %s" % [hero_id, ", ".join(row)])
	_check(coherent, "toda pareja rechazada lo hace con «weapon_error» (%d con WRONG_WEAPON)" % rejected_wrong)


# ================================================================ muestreo (10, parte 1)

func _start_combat(cells: Dictionary) -> void:
	await _end_combat()
	for entity_id: String in [PLAYER, E1]:
		if Characters.has_entity(entity_id):
			EntityLifecycle.unregister_everywhere(entity_id)
		var definition_id: String = PLAYER_DEFINITION if entity_id == PLAYER else "telmori_wolf_base"
		Characters.register_entity(entity_id, definition_id)
		Resources.register_entity(entity_id)
		Skills.register_entity_skills(entity_id, Characters.get_definition(definition_id).skills)
	Equipment.register_entity(PLAYER)
	Resources.set_resource(PLAYER, "health", Resources.get_resource_state(PLAYER, "health").max_effective)
	Resources.set_resource(PLAYER, "stamina", Resources.get_resource_state(PLAYER, "stamina").max_effective)
	GameLoop.start_combat([E1])
	for i in 600:
		if GameLoop.is_in_combat() and GameLoop.get_current_phase() == SELECT:
			break
		await get_tree().process_frame
	var board: CombatBoardState = Combat.get("_board")
	board.reset()
	for entity_id: String in cells:
		board.place(entity_id, cells[entity_id])
	# Cualquier otro combatiente (p. ej. un compañero del grupo) también necesita casilla propia
	var spare: int = 0
	var others: Array[String] = Combat.get_combatant_ids(CombatTags.SIDE_ALLY)
	others.append_array(Combat.get_opponent_ids(PLAYER))
	for other_id in others:
		if not cells.has(other_id) and not board.has(other_id):
			board.place(other_id, Vector2i(0, spare))
			spare += 1


## Lo que el muestreador NO debe cambiar: casillas, presupuesto, PV, ronda y fase.
func _observable() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for entity_id in [PLAYER, E1]:
		parts.append("%s@%s hp=%s mv=%d" % [entity_id, str(Combat.get_cell(entity_id)), str(Combat.get_hp_ratio(entity_id)), Combat.get_movement_left(entity_id)])
	parts.append("round=%d phase=%d step=%d" % [GameLoop.round_number, GameLoop.get_current_phase(), GameLoop.get_turn_step_id()])
	return " | ".join(parts)


func _test_sampler() -> void:
	print("-- muestreo observacional (BoardSampler)")
	var roles: Array[String] = ["player"]
	await _start_combat({PLAYER: Vector2i(0, 5), E1: Vector2i(17, 5)})
	Combat.range_enforced_roles = roles
	var connections_before: int = EventBus.turn_phase_changed.get_connections().size()
	var sampler: RefCounted = SamplerScript.new()
	sampler.enabled = false
	sampler.attach()
	_check(not sampler.is_attached() and EventBus.turn_phase_changed.get_connections().size() == connections_before, "desactivado: no conecta nada")
	sampler.enabled = true
	sampler.attach()
	sampler.begin()
	_check(sampler.is_attached() and EventBus.turn_phase_changed.get_connections().size() == connections_before + 1, "activado: se engancha a la fase (observador más)")

	seed(5)
	var expected_random: int = randi()
	seed(5)
	var observed_before: String = _observable()
	sampler._check_invariants("test")
	sampler._sample_turn(PLAYER, "test")
	sampler._sample_turn(PLAYER, "test")   # mismo paso lógico: no se cuenta dos veces
	_check(randi() == expected_random, "no consume el RNG")
	_check(_observable() == observed_before, "no cambia casillas, presupuesto, PV, ronda, fase ni paso")
	var first: Dictionary = sampler.finish()
	_check(first["violation_count"] == 0, "tablero sano: sin violaciones de invariantes")
	_check(first["counts"]["turns"] == 1, "una oportunidad por paso lógico aunque se reemita la fase")
	_check(first["counts"]["turns_without_target"] == 1 and first["without_target_by_reason"].get("blocked", 0) == 1,
			"enemigo lejos y sin moverse: turno sin objetivo, motivo «blocked» (con presupuesto y casillas libres)")

	GameLoop.call("_begin_turn_step")
	var no_path: Array[Vector2i] = []
	sampler._on_moved(PLAYER, Vector2i(0, 5), Vector2i(1, 5), no_path, 1, 3)
	sampler._sample_turn(PLAYER, "test")
	var second: Dictionary = sampler.finish()
	_check(second["without_target_by_reason"].get("approaching", 0) == 1, "tras moverse y seguir sin llegar: motivo «approaching»")

	# Invariante rota: un actor vivo sin casilla
	var board: CombatBoardState = Combat.get("_board")
	board.remove(PLAYER)
	sampler._check_invariants("test")
	var broken: Dictionary = sampler.finish()
	var kinds: Array = []
	for violation: Dictionary in broken["violations"]:
		kinds.append(violation["kind"])
	_check(kinds.has("no_cell"), "detecta un actor vivo sin casilla")
	sampler.detach()
	_check(not sampler.is_attached() and EventBus.turn_phase_changed.get_connections().size() == connections_before, "al soltarlo, no queda conectado")
	await _end_combat()


# ================================================================ el muestreo no altera los eventos (10, parte 2)

func _projection(dir_path: String) -> Array:
	var rows: Array = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return rows
	var names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.begins_with(CombatTelemetry.FILE_PREFIX) and file_name.get_extension() == CombatTelemetry.FILE_EXTENSION:
			names.append(file_name)
	names.sort()
	for file_name in names:
		var combat_rows: Array = []
		for line in FileAccess.get_file_as_string("%s/%s" % [dir_path, file_name]).split("\n", false):
			var event: Variant = JSON.parse_string(line)
			if typeof(event) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = {}
			for key in ["event", "event_seq", "round", "actor_id", "action_id", "status", "target_ids", "from", "to", "cost", "damage", "reason_code", "outcome", "rounds", "reserve"]:
				if (event as Dictionary).has(key):
					item[key] = (event as Dictionary)[key]
			combat_rows.append(JSON.stringify(item))
		rows.append(combat_rows)
	return rows


## El ejecutor no vacía su carpeta: sin esto, los combates de una ejecución anterior se mezclan con los de ahora.
func _clear_dir(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


func _run_mini_series(label: String, sampling: bool) -> Dictionary:
	_clear_dir("%s/%s" % [RunnerScript.OUTPUT_ROOT, label])
	var runner: Node = RunnerScript.new()
	runner.set_meta("manual", true)
	add_child(runner)
	runner._data = RunnerScript._load_json(SCENARIOS_PATH)
	runner._label = label
	runner._write_report = false
	runner._sampling_on = sampling
	runner._movement_policy = "advance"
	var enforce: Array[String] = ["player", "enemy", "companion"]
	var moving: Array[String] = ["enemy", "companion"]
	runner._range_roles = enforce
	runner._ai_movement_roles = moving
	var ids: Array = (runner._data.get("scenarios", {}) as Dictionary).keys()
	ids.sort()
	var scenario_ids: Array[String] = []
	for scenario_id in ids:
		if not runner._is_chain(String(scenario_id)):
			scenario_ids.append(String(scenario_id))
			break
	var defaults: Dictionary = runner._data.get("defaults", {})
	var summary: Dictionary = await runner._run_series(scenario_ids, 2, int(defaults.get("seed_base", 1000)), String(defaults.get("mira_order", "free")))
	var out_dir: String = String(runner._out_dir)
	runner.queue_free()
	return {"summary": summary, "dir": out_dir}


func _test_sampling_does_not_change_events() -> void:
	print("-- el muestreo no altera los eventos (2 combates reales, advance + reglas completas, con y sin muestreo)")
	var off: Dictionary = await _run_mini_series("iam2c1a_off", false)
	var on: Dictionary = await _run_mini_series("iam2c1a_on", true)
	var rows_off: Array = _projection(String(off["dir"]))
	var rows_on: Array = _projection(String(on["dir"]))
	_check(rows_off.size() == 2 and rows_on.size() == 2, "dos combates en cada serie")
	var identical: bool = rows_off.size() == rows_on.size()
	for i in mini(rows_off.size(), rows_on.size()):
		identical = identical and rows_off[i] == rows_on[i]
	_check(identical, "los eventos de cada combate son idénticos con y sin muestreo (%d y %d eventos)" % [_count(rows_off), _count(rows_on)])
	var moves: int = 0
	for combat_rows: Array in rows_on:
		for row: String in combat_rows:
			if row.contains("\"event\":\"move\""):
				moves += 1
	_check(moves > 0, "la comparación incluye movimientos (%d eventos move)" % moves)
	_check(FileAccess.file_exists("%s/sampling.jsonl" % String(on["dir"])) and not FileAccess.file_exists("%s/sampling.jsonl" % String(off["dir"])),
			"el muestreo va a un fichero lateral y solo si se pide")
	var runs_on: String = FileAccess.get_file_as_string("%s/runs.jsonl" % String(on["dir"]))
	var runs_off: String = FileAccess.get_file_as_string("%s/runs.jsonl" % String(off["dir"]))
	_check(runs_on.contains("\"sampling\"") and not runs_off.contains("\"sampling\""), "runs.jsonl solo lleva el resumen del muestreo si está activo")
	_check(not runs_on.contains("\"violation_count\":1") and not runs_on.contains("\"violation_count\":2"), "sin violaciones de invariantes en esos combates")


func _count(rows: Array) -> int:
	var total: int = 0
	for combat_rows: Array in rows:
		total += combat_rows.size()
	return total
